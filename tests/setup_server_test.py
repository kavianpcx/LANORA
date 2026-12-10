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
[[ ${BLOCK_PORTS:-0} == 1 ]] && echo 'LISTEN 0 4096 0.0.0.0:443'
exit 0
""")
        self.fake("curl", """#!/bin/bash
[[ "$*" == *'--connect-to '* && "$*" == *'/api/v1/health' && "$*" != *'--insecure'* ]]
""")

    def fake(self, name, contents):
        executable = self.bin / name
        executable.write_text(contents)
        executable.chmod(0o755)

    def setup(self, hostname, route_ip, block_ports=False):
        return subprocess.run(
            ["bash", "LANORA/scripts/setup-server.sh"],
            input=f"{hostname}\n\nstrong-test-password\nstrong-test-password\n",
            cwd=self.root, env={**os.environ, "PATH": f"{self.bin}:{os.environ['PATH']}", "ROUTE_IP": route_ip, "BLOCK_PORTS": str(int(block_ports))},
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

    def test_busy_port_does_not_change_env(self):
        result = self.setup("", "8.8.4.4", block_ports=True)
        self.assertEqual(result.returncode, 1)
        self.assertIn("already in use", result.stderr)
        self.assertFalse((self.checkout / ".env").exists())

if __name__ == "__main__":
    unittest.main()
