#!/usr/bin/env python3
"""Check the Sparkle tools each release workflow downloads against what it builds.

Every `sparkle-version` in a release workflow must match the Sparkle pin in each
lockfile that release builds against: the Package.resolved of every Xcode project
the workflow names in `project-name`, plus the extra lockfiles listed below. Each
`sparkle-version` needs its own `sparkle-sha256` of 64 hex characters, and one
Sparkle version must have the same sha256 wherever it is pinned.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys

# Each release workflow, and the lockfiles it must match besides those of the Xcode
# projects it names in `project-name`.
WORKFLOWS: tuple[tuple[str, tuple[str, ...]], ...] = (
    (".github/workflows/release.yml", ()),
    (".github/workflows/release-punkto.yml", ("packages/Punkto/Package.resolved",)),
)

# Where Xcode keeps the resolved packages of a project.
XCODE_LOCKFILE = "project.xcworkspace/xcshareddata/swiftpm/Package.resolved"

SHA256_RE = re.compile(r"[0-9a-fA-F]{64}")


def _parse_yaml_scalar(raw: str) -> str:
    value = raw.strip()
    if value and value[0] in ('"', "'"):
        quote = value[0]
        end = value.find(quote, 1)
        if end != -1:
            return value[1:end].strip()
    if " #" in value:
        value = value.split(" #", 1)[0].strip()
    return value


def read_workflow_values(path: Path, key: str) -> list[tuple[int, str]]:
    """Every `key:` line in the workflow, empty values included."""
    if not path.is_file():
        raise ValueError(f"missing workflow file: {path}")
    pattern = re.compile(rf"^\s*{re.escape(key)}:\s*(.*?)\s*$")
    found: list[tuple[int, str]] = []
    for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        match = pattern.match(line)
        if match:
            found.append((lineno, _parse_yaml_scalar(match.group(1))))
    return found


def read_resolved_sparkle_version(path: Path) -> str:
    if not path.is_file():
        raise ValueError(f"missing Package.resolved: {path}")
    data = json.loads(path.read_text(encoding="utf-8"))
    pins = data.get("pins") if isinstance(data, dict) else None
    if isinstance(pins, list):
        for pin in pins:
            if not isinstance(pin, dict):
                continue
            identity = pin.get("identity")
            state = pin.get("state")
            if isinstance(identity, str) and identity.lower() == "sparkle" and isinstance(state, dict):
                version = state.get("version")
                if isinstance(version, str) and version:
                    return version
    raise ValueError(f"missing sparkle pin version in {path}")


def release_lockfiles(root: Path, workflow_rel: str, extra: tuple[str, ...], errors: list[str]) -> list[str]:
    """The lockfiles of the Xcode projects the workflow builds, then the extra ones."""
    lockfiles: list[str] = []
    for lineno, project in read_workflow_values(root / workflow_rel, "project-name"):
        if not project.endswith(".xcodeproj"):
            errors.append(f"{workflow_rel}:{lineno} has project-name {project!r}, not an .xcodeproj path")
            continue
        lockfiles.append(f"{project}/{XCODE_LOCKFILE}")
    lockfiles.extend(extra)
    if not lockfiles:
        errors.append(f"{workflow_rel} names no project-name or lockfile to check Sparkle against")
    return list(dict.fromkeys(lockfiles))


def check_root(root: Path) -> list[str]:
    errors: list[str] = []
    # Each Sparkle version, the sha256 values pinned with it and where.
    sha_pins: dict[str, list[tuple[str, str]]] = {}
    for workflow_rel, extra_lockfiles in WORKFLOWS:
        try:
            wf_versions = read_workflow_values(root / workflow_rel, "sparkle-version")
            wf_shas = read_workflow_values(root / workflow_rel, "sparkle-sha256")
            lockfiles = release_lockfiles(root, workflow_rel, extra_lockfiles, errors)
        except (OSError, ValueError) as exc:
            errors.append(str(exc))
            continue
        if not wf_versions:
            errors.append(f"missing sparkle-version in {workflow_rel}")
        if not wf_shas:
            errors.append(f"missing sparkle-sha256 in {workflow_rel}")
        for lineno, wf_ver in wf_versions:
            if not wf_ver:
                errors.append(f"{workflow_rel}:{lineno} has an empty sparkle-version")
        for lineno, sha in wf_shas:
            if not sha:
                errors.append(f"{workflow_rel}:{lineno} has an empty sparkle-sha256")
            elif not SHA256_RE.fullmatch(sha):
                errors.append(f"{workflow_rel}:{lineno} has sparkle-sha256 {sha!r}, not 64 hex characters")
        if wf_versions and wf_shas and len(wf_versions) != len(wf_shas):
            errors.append(
                f"{workflow_rel} has {len(wf_versions)} sparkle-version and {len(wf_shas)} sparkle-sha256 "
                "entries; each sparkle-version needs its own sparkle-sha256"
            )
        else:
            for (_, wf_ver), (sha_line, sha) in zip(wf_versions, wf_shas):
                if wf_ver and SHA256_RE.fullmatch(sha):
                    sha_pins.setdefault(wf_ver, []).append((f"{workflow_rel}:{sha_line}", sha.lower()))
        for resolved_rel in lockfiles:
            try:
                res_ver = read_resolved_sparkle_version(root / resolved_rel)
            except (OSError, ValueError) as exc:
                errors.append(str(exc))
                continue
            for lineno, wf_ver in wf_versions:
                if wf_ver and wf_ver != res_ver:
                    errors.append(
                        f"Sparkle version mismatch: {workflow_rel}:{lineno} has {wf_ver!r}, "
                        f"but {resolved_rel} pins {res_ver!r}"
                    )
    for version, pins in sha_pins.items():
        if len({sha for _, sha in pins}) > 1:
            listed = ", ".join(f"{where} has {sha}" for where, sha in pins)
            errors.append(f"Sparkle {version!r} has different sparkle-sha256 values: {listed}")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Verify release workflow sparkle-version and sparkle-sha256 against Package.resolved."
    )
    parser.add_argument("--root", default=".", help="Repository root directory.")
    args = parser.parse_args()

    errors = check_root(Path(args.root).resolve())
    if errors:
        for err in errors:
            print(f"error: {err}", file=sys.stderr)
        return 1
    print("OK: release workflow Sparkle versions and sha256 values match Package.resolved.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
