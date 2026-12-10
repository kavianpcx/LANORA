#!/usr/bin/env python3
"""Load an independently verified LANORA CI image bundle; never start services."""

import argparse
import hashlib
import hmac
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tarfile
import tempfile

ROLES = {"api": "api", "easytier": "relay", "caddy": "proxy"}
HEX64 = re.compile(r"[a-f0-9]{64}")
HEX40 = re.compile(r"[a-f0-9]{40}")
CONFIG = re.compile(r"(?:blobs/sha256/([a-f0-9]{64})|([a-f0-9]{64})\.json)")
MAX_ARCHIVE_BYTES = 2 * 1024**3


def checked_copy(source, snapshot, expected):
    sha = hashlib.sha256()
    fd = os.open(source, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as src, snapshot.open("xb") as dest:
        meta = os.fstat(src.fileno())
        if not stat.S_ISREG(meta.st_mode) or not 1 <= meta.st_size <= MAX_ARCHIVE_BYTES:
            raise ValueError("Bundle must be a regular file, at most 2 GiB.")
        total = 0
        while data := src.read(1024 * 1024):
            total += len(data)
            if total > MAX_ARCHIVE_BYTES:
                raise ValueError("Bundle exceeds the 2 GiB limit.")
            sha.update(data)
            dest.write(data)
    if not hmac.compare_digest(sha.hexdigest(), expected):
        raise ValueError("Bundle SHA-256 did not match; Docker was not contacted.")


def manifest_ids(snapshot, allowed_tags):
    metadata = {}
    with tarfile.open(snapshot, "r:*") as archive:
        for member in archive:
            name = member.name.removeprefix("./")
            if name not in ("manifest.json", "index.json", "repositories"):
                continue
            if name in metadata or not member.isfile() or not 1 <= member.size <= 64 * 1024:
                raise ValueError(f"Expected a single, small, regular {name}.")
            with archive.extractfile(member) as f:
                metadata[name] = json.load(f)
    manifest = metadata.get("manifest.json")
    if not isinstance(manifest, list) or len(manifest) != len(allowed_tags):
        raise ValueError("Expected exactly three images in a Docker-save archive.")
    # Docker's legacy and OCI loaders can use additional name metadata. Do
    # not let those routes see names the Docker-save manifest did not permit.
    if "repositories" in metadata:
        repositories = metadata["repositories"]
        if not isinstance(repositories, dict) or any(not isinstance(tags, dict) for tags in repositories.values()):
            raise ValueError("Invalid legacy repository metadata.")
        old_tags = {f"{repo}:{tag}" for repo, tags in repositories.items() for tag in tags}
        if old_tags != allowed_tags:
            raise ValueError("Unexpected tag in legacy repository metadata.")
    if "index.json" in metadata:
        index = metadata["index.json"]
        descriptors = index.get("manifests") if isinstance(index, dict) else None
        registered = set()
        if not isinstance(descriptors, list) or len(descriptors) != len(allowed_tags):
            raise ValueError("Unexpected image count in OCI index.")
        for item in descriptors:
            attrs = item.get("annotations") if isinstance(item, dict) else None
            if not isinstance(attrs, dict):
                raise ValueError("OCI image does not declare its test-scoped tag.")
            name = attrs.get("io.containerd.image.name")
            ref = attrs.get("org.opencontainers.image.ref.name")
            canonical = name.removeprefix("docker.io/library/") if isinstance(name, str) else None
            if canonical not in allowed_tags or ref not in (canonical, canonical.rsplit(":", 1)[1]):
                raise ValueError("Unexpected tag in OCI image index.")
            registered.add(canonical)
        if registered != allowed_tags:
            raise ValueError("OCI image tags are incomplete or duplicated.")
    result = {}
    for entry in manifest:
        if not isinstance(entry, dict):
            raise ValueError("Invalid image manifest entry.")
        tags, config = entry.get("RepoTags"), entry.get("Config")
        if not isinstance(tags, list) or len(tags) != 1 or not isinstance(tags[0], str):
            raise ValueError("Each image must have one test-scoped tag.")
        tag = tags[0]
        match = CONFIG.fullmatch(config) if isinstance(config, str) else None
        if tag in result or tag not in allowed_tags or not match:
            raise ValueError("Unexpected image tag or configuration digest.")
        result[tag] = "sha256:" + next(group for group in match.groups() if group)
    return result


def docker_capture(*args):
    return subprocess.run(("docker", *args), check=True, text=True, stdout=subprocess.PIPE).stdout


def load(bundle, pin, revision):
    if not HEX64.fullmatch(pin) or not HEX40.fullmatch(revision):
        raise ValueError("Give an independently trusted lowercase SHA-256 and full commit SHA.")
    tags = {k: f"lanora-offline-{v}:{revision}" for k, v in ROLES.items()}
    with tempfile.TemporaryDirectory(prefix="lanora-offline-") as scratch:
        snapshot = Path(scratch) / "bundle.tar"
        checked_copy(bundle, snapshot, pin)
        ids = manifest_ids(snapshot, set(tags.values()))
        installed = set(docker_capture("image", "ls", "--format", "{{.Repository}}:{{.Tag}}").splitlines())
        if installed.intersection(ids):
            raise ValueError("A candidate tag already exists; no images were loaded. Use a disposable daemon.")
        subprocess.run(("docker", "load", "--input", str(snapshot)), check=True, stdout=sys.stderr)
        for tag, iid in ids.items():
            if docker_capture("image", "inspect", "--format", "{{.Id}}", tag).strip() != iid:
                raise ValueError("The loaded image ID differs from its manifest. Do not start the stack.")
    # Requires Compose 2.24.4+ for !reset. Test-only use with the matching checkout.
    print("services:")
    for service, tag in tags.items():
        print(f"  {service}:")
        if service != "easytier":
            print("    build: !reset null")
        print(f"    image: {tag}\n    pull_policy: never")


def main():
    parser = argparse.ArgumentParser(description=__doc__, epilog=(
        "Use only artifacts from trusted CI, with their checksum obtained independently. "
        "Only for a disposable Docker daemon. An interrupted or failed Docker load can leave image layers; "
        "it does not alter a deployment. Redirect stdout to an optional Compose override (v2.24.4+)."
    ))
    parser.add_argument("bundle", type=Path)
    parser.add_argument("sha256")
    parser.add_argument("revision")
    args = parser.parse_args()
    try:
        load(args.bundle, args.sha256, args.revision)
    except (ValueError, OSError, tarfile.TarError, subprocess.CalledProcessError) as err:
        parser.exit(1, f"LANORA offline test: {err}\n")


if __name__ == "__main__":
    main()
