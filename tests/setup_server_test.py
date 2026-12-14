"""Fresh setup with simulated OS routing and Docker; does not deploy services."""
import os
from pathlib import Path
import shutil
import stat
import subprocess
import tempfile
import unittest


REPO = Path(__file__).resolve().parents[1]


class SetupServer(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.checkout = self.root / "LANORA"
        (self.checkout / "scripts").mkdir(parents=True)
        for name in ("scripts/setup-server.sh", "scripts/server.sh", ".env.example", "docker-compose.yml"):
            shutil.copyfile(REPO / name, self.checkout / name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.fake("docker", '''#!/bin/bash
case "$*" in
  'compose version'|'info'|'compose config --quiet'|'compose up -d --build') exit 0 ;;
  'compose exec -T api /lanora-api player-auth status') echo 'Player password: required' ;;
  'compose exec -T api /lanora-api player-auth set') cat >/dev/null ;;
esac
''')
        self.fake("ip", '''#!/bin/bash
[[ "$*" == '-4 route get 192.0.2.1' ]] || exit 1
[[ -n "$ROUTE_IP" ]] || exit 1
printf '192.0.2.1 via 10.1.0.1 dev eth0 src %s uid 1000\\n' "$ROUTE_IP"
''')

        self.fake("ss", """#!/bin/bash
[[ ${BLOCK_PORTS:-0} == 1 && ( -z ${BLOCK_FILTER:-} || "$*" == *"$BLOCK_FILTER"* ) ]] && echo 'LISTEN 0 4096 0.0.0.0:443'
exit 0
""")
        self.fake("curl", """#!/bin/bash
[[ "$*" == *'--connect-to '* && "$*" == *'/api/v1/health' && "$*" != *'--insecure'* ]]
""")

    def fake(self, name, contents):
        executable = self.bin / name
        executable.write_text(contents)
        executable.chmod(0o755)

    def setup(self, hostname, route_ip, block_ports=False, args=(), *, answers="yes\nstrong-test-password\nstrong-test-password\n", **extra_env):
        env = {**os.environ, "PATH": f"{self.bin}:{os.environ['PATH']}", "ROUTE_IP": route_ip, "BLOCK_PORTS": str(int(block_ports))}
        if "LANORA_HTTPS_PORT" not in extra_env and "PORT" not in extra_env:
            env["LANORA_HTTPS_PORT"] = "443"
        env.update(extra_env)
        return subprocess.run(
            ["bash", "LANORA/scripts/setup-server.sh", *args],
            input=f"{hostname}\n{answers}",
            cwd=self.root, env=env,
            capture_output=True, text=True, timeout=10,
        )

    def test_primary_ip_is_read_only_hint_and_https_hostname_is_printed(self):
        result = self.setup("games.example.org", "10.1.0.5")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("Detected public IPv4", result.stdout)
        self.assertIn("hosting panel", result.stdout)
        self.assertIn("Player address (verify HTTPS from another network): https://games.example.org", result.stdout)
        self.assertNotIn("strong-test-password", result.stdout + result.stderr)
        env = self.checkout / ".env"
        self.assertEqual(stat.S_IMODE(env.stat().st_mode), 0o600)
        self.assertIn("LANORA_RELAY_PEER_URL=tcp://games.example.org:11010", env.read_text())
        self.assertNotIn("10.1.0.5", env.read_text())

    def test_empty_or_invalid_choice_is_not_implicit_yes(self):
        result = self.setup("games.example.org", "", answers="\nmaybe\n")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stderr.count("Require a password"), 3)
        self.assertIn("there is no default", result.stderr)
        self.assertIn("before starting LANORA", result.stderr)
        self.assertFalse((self.checkout / ".env").exists())

    def test_yes_cannot_turn_an_empty_password_into_a_generated_password(self):
        result = self.setup("games.example.org", "", answers="yes\n\n\n")
        self.assertEqual(result.returncode, 1)
        self.assertIn("The password cannot be empty.", result.stderr)
        self.assertIn("The player password was not set.", result.stderr)
        self.assertNotIn("Player password protection is enabled", result.stdout)
        self.assertIn("LANORA_SHARED_NETWORK_CODE=\n", (self.checkout / ".env").read_text())

    def test_visible_password_opt_in_never_echoes_piped_input(self):
        result = self.setup("games.example.org", "", LANORA_SHOW_PLAYER_PASSWORD="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("strong-test-password", result.stdout + result.stderr)
        self.assertNotIn("first password entry is visible", result.stdout + result.stderr)
        self.assertIn("Player address (verify HTTPS from another network): https://games.example.org", result.stdout)

    def test_eof_during_password_confirmation_does_not_set_password(self):
        result = self.setup("games.example.org", "", answers="yes\nstrong-test-password\n")
        self.assertEqual(result.returncode, 1)
        self.assertIn("Password confirmation ended. No player password was changed.", result.stderr)
        self.assertNotIn("Player password protection is enabled", result.stdout)
        self.assertNotIn("strong-test-password", result.stdout + result.stderr)

    def test_mixed_case_explicit_no_and_restart_preserve_policy(self):
        result = self.setup("games.example.org", "", answers="nO\n")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Password protection is disabled".lower(), result.stdout.lower())
        env = self.checkout / ".env"
        previous = env.read_bytes()
        result = self.setup("", "", answers="")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("Require a password", result.stderr)
        self.assertIn("Player access is kept", result.stdout)
        self.assertEqual(env.read_bytes(), previous)

    def test_no_route_has_manual_fallback(self):
        result = self.setup("games.example.org", "")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("No public IPv4 detected", result.stdout)
        self.assertIn("hosting panel", result.stdout)

    def test_rejects_nonpublic_ip_and_invalid_hostname_before_creating_env(self):
        for invalid in ("203.0.113.8", "2001:db8::8", "games..example.org", "https://games.example.org", "games.example.org/test"):
            with self.subTest(invalid=invalid):
                result = self.setup(invalid, "203.0.113.8")
                self.assertEqual(result.returncode, 1)
                self.assertIn("Enter a public IPv4 or DNS hostname", result.stderr)
                self.assertFalse((self.checkout / ".env").exists())

    def test_enter_selects_detected_public_ip_and_verifies_https(self):
        result = self.setup("", "8.8.4.4")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Detected public IPv4: 8.8.4.4", result.stdout)
        self.assertIn("Player address (verified locally; test from another network): https://8.8.4.4", result.stdout)
        env = (self.checkout / ".env").read_text()
        self.assertIn("LANORA_PUBLIC_HOST=8.8.4.4", env)
        self.assertIn("LANORA_RELAY_PEER_URL=tcp://8.8.4.4:11010", env)
        self.assertIn("LANORA_CADDY_CONFIG=Caddyfile.ip", env)

    def test_assigned_port_environment_is_used_for_https_and_client_url(self):
        self.fake("curl", """#!/bin/bash
[[ "$*" == *'--connect-to games.example.org:18443:127.0.0.1:18443'* &&
   "$*" == *'https://games.example.org:18443/api/v1/health'* && "$*" != *'--insecure'* ]]
""")
        result = self.setup("games.example.org", "", PORT="18443")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Player address (verified locally; test from another network): https://games.example.org:18443", result.stdout)
        saved = (self.checkout / ".env").read_text()
        self.assertIn("LANORA_CADDY_CONFIG=Caddyfile.custom-port", saved)
        self.assertIn("LANORA_HTTPS_PORT=18443", saved)
        self.assertNotIn("COMPOSE_FILE=", saved)
        self.assertNotIn("LANORA_TLS_CERT=", saved)

    def test_custom_port_prompt_is_used_when_host_has_no_port_environment(self):
        result = self.setup("games.example.org", "", LANORA_HTTPS_PORT="", answers="18443\nno\n")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Player address (verified locally; test from another network): https://games.example.org:18443", result.stdout)
        saved = (self.checkout / ".env").read_text()
        self.assertIn("LANORA_HTTPS_PORT=18443", saved)
        self.assertIn("Caddyfile.custom-port", saved)
        self.assertNotIn("COMPOSE_FILE=", saved)

    def test_busy_port_does_not_change_env(self):
        result = self.setup("", "8.8.4.4", block_ports=True)
        self.assertEqual(result.returncode, 1)
        self.assertIn("already in use", result.stderr)
        self.assertFalse((self.checkout / ".env").exists())

    def signed_tls(self):
        def run(*args):
            subprocess.run(["openssl", *args], cwd=self.root, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        (self.root / "leaf.ext").write_text("subjectAltName=DNS:games.example.org,IP:8.8.4.4\nextendedKeyUsage=serverAuth\n")
        run("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1", "-subj", "/CN=Test Root",
            "-addext", "basicConstraints=critical,CA:TRUE", "-keyout", "ca.key", "-out", "ca.crt")
        run("req", "-newkey", "rsa:2048", "-nodes", "-subj", "/CN=games.example.org",
            "-keyout", "leaf.key", "-out", "leaf.csr")
        run("x509", "-req", "-in", "leaf.csr", "-CA", "ca.crt", "-CAkey", "ca.key", "-CAcreateserial",
            "-out", "leaf.crt", "-days", "1", "-extfile", "leaf.ext")
        return ("--https-port", "8443", "--tls-cert", str(self.root / "leaf.crt"),
                "--tls-key", str(self.root / "leaf.key"))

    def test_custom_port_ignores_legacy_port_collision_and_persists_address(self):
        args = self.signed_tls()
        self.fake("curl", """#!/bin/bash
[[ "$*" == *'--connect-to games.example.org:8443:127.0.0.1:8443'* &&
   "$*" == *'https://games.example.org:8443/api/v1/health'* && "$*" != *'--insecure'* ]]
""")
        result = self.setup("games.example.org", "", True, args, SSL_CERT_FILE=str(self.root / "ca.crt"), BLOCK_FILTER=":443")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Player address (verified locally; test from another network): https://games.example.org:8443", result.stdout)
        saved = (self.checkout / ".env").read_text()
        self.assertIn("LANORA_RELAY_PEER_URL=tcp://games.example.org:11010", saved)
        self.assertIn("LANORA_HTTPS_PORT=8443", saved)
        result = self.setup("games.example.org", "")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("https://games.example.org:8443", result.stdout)
        self.assertEqual(saved, (self.checkout / ".env").read_text())

    def test_custom_port_refuses_busy_port_bad_host_untrusted_cert_and_key_mismatch(self):
        args = self.signed_tls()
        ca = str(self.root / "ca.crt")
        result = self.setup("games.example.org", "", True, args, SSL_CERT_FILE=ca, BLOCK_FILTER=":8443")
        self.assertIn("8443 is already in use", result.stderr)
        result = self.setup("wrong.example.org", "", False, args, SSL_CERT_FILE=ca)
        self.assertIn("must be trusted", result.stderr)
        result = self.setup("games.example.org", "", False, args)
        self.assertIn("must be trusted", result.stderr)
        result = self.setup("games.example.org", "", False, (*args[:-1], str(self.root / "ca.key")), SSL_CERT_FILE=ca)
        self.assertIn("do not match", result.stderr)
        self.assertFalse((self.checkout / ".env").exists())

    def test_custom_port_does_not_claim_verified_when_https_is_unreachable(self):
        args = self.signed_tls()
        self.fake("curl", "#!/bin/bash\nexit 7\n")
        self.fake("sleep", "#!/bin/bash\nexit 0\n")
        result = self.setup("games.example.org", "", False, args, SSL_CERT_FILE=str(self.root / "ca.crt"))
        self.assertEqual(result.returncode, 1)
        self.assertIn("HTTPS was not verified", result.stderr)
        self.assertNotIn("Player address (verified locally", result.stdout)
        self.assertTrue((self.checkout / ".env").exists())  # can retry after fixing the listener

    def test_custom_port_rejects_the_relay_port(self):
        result = self.setup("games.example.org", "", False, ("--https-port", "11010"))
        self.assertIn("reserved for the relay", result.stderr)
        self.assertFalse((self.checkout / ".env").exists())

if __name__ == "__main__":
    unittest.main()
