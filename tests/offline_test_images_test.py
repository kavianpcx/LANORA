"""Non-Docker fixtures for failure ordering and Compose override generation."""
import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/load-offline-test-images.py"
REVISION = "a" * 40


class LoaderTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.archive = self.root / "example.tar"
        self.trace = self.root / "trace"
        self.tags = {f"lanora-offline-{role}:{REVISION}": suffix * 64
                     for role, suffix in (("api", "a"), ("relay", "b"), ("proxy", "c"))}
        docker = self.root / "docker"
        docker.write_text("""#!/usr/bin/env python3
import json, os, sys
args = sys.argv[1:]
with open(os.environ["DOCKER_FIXTURE_TRACE"], "a") as f:
    f.write(" ".join(args[:2]) + "\\n")
if args[:2] == ["image","ls"]:
    print(os.environ.get("DOCKER_FIXTURE_EXISTING", ""))
elif args[0] == "load":
    assert args[1] == "--input"
    assert os.path.isfile(args[2])
    print("Mocked docker load")
elif args[:2] == ["image","inspect"]:
    tags = json.loads(os.environ["DOCKER_FIXTURE_IDS"])
    print("sha256:"+tags[args[-1]])
else:
    raise SystemExit(99)
""")
        docker.chmod(0o700)

    def run_loader(self, pin=None, existing="", entries=None, duplicate=False, index=None):
        if entries is None:
            entries = [{"RepoTags": [tag], "Config": "blobs/sha256/"+iid, "Layers": []}
                       for tag, iid in self.tags.items()]
        with tarfile.open(self.archive, "w") as archive:
            info = {"manifest.json": entries}
            if duplicate:
                info["./manifest.json"] = entries
            if index is not None:
                info["index.json"] = index
            for name, value in info.items():
                payload = json.dumps(value).encode()
                member = tarfile.TarInfo(name)
                member.size = len(payload)
                archive.addfile(member, io.BytesIO(payload))
        if pin is None:
            pin = hashlib.sha256(self.archive.read_bytes()).hexdigest()
        result = subprocess.run(
            [sys.executable, SCRIPT, self.archive, pin, REVISION],
            env={**os.environ, "PATH": f"{self.root}:{os.environ['PATH']}",
                 "DOCKER_FIXTURE_TRACE": str(self.trace), "DOCKER_FIXTURE_IDS": json.dumps(self.tags),
                 "DOCKER_FIXTURE_EXISTING": existing},
            text=True, capture_output=True,
        )
        events = self.trace.read_text().splitlines() if self.trace.exists() else []
        return result, events

    def test_bad_checksum_does_not_contact_docker(self):
        result, events = self.run_loader(pin="f"*64)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("SHA-256 did not match", result.stderr)
        self.assertEqual(events, [])
        self.assertEqual(result.stdout, "")

    def test_unexpected_tags_does_not_contact_docker(self):
        tags = list(self.tags)
        tags[0] = f"production-api:{REVISION}"
        entries = [{"RepoTags":[tag],"Config":"c"*64+".json"} for tag in tags]
        result, events = self.run_loader(entries=entries)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(events, [])
        self.assertEqual(result.stdout, "")

    def test_duplicate_manifest_not_loaded(self):
        result, events = self.run_loader(duplicate=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(events, [])

    def test_conflicting_oci_tags_never_loaded(self):
        names = list(self.tags)
        names[0] = f"production-api:{REVISION}"
        index = {"manifests": [{"annotations": {
            "io.containerd.image.name": f"docker.io/library/{name}",
            "org.opencontainers.image.ref.name": REVISION,
        }} for name in names]}
        result, events = self.run_loader(index=index)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(events, [])
        self.assertEqual(result.stdout, "")

    def test_existing_tag_never_replaced(self):
        result, events = self.run_loader(existing=next(iter(self.tags)))
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(events, ["image ls"])
        self.assertEqual(result.stdout, "")

    def test_success_only_loads_and_inspects_candidate(self):
        index = {"manifests": [{"annotations": {
            "io.containerd.image.name": f"docker.io/library/{name}",
            "org.opencontainers.image.ref.name": REVISION,
        }} for name in self.tags]}
        result, events = self.run_loader(index=index)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["image ls", "load --input", *["image inspect"]*3])
        self.assertEqual(result.stdout.count("pull_policy: never"), 3)
        self.assertEqual(result.stdout.count("build: !reset null"), 2)
        for tag in self.tags:
            self.assertIn(tag, result.stdout)
        self.assertNotIn("Mocked docker load", result.stdout)

if __name__ == "__main__":
    unittest.main()
