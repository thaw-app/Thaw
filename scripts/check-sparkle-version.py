#!/usr/bin/env python3
"""Check the Sparkle tools each release workflow downloads against what it builds.

Every mapping that pins sparkle-version must pin sparkle-sha256 beside it. Every
sparkle-version must match each lockfile its release builds against, and one version
must have the same sparkle-sha256 wherever it is pinned.

The workflows are read line by line, without a YAML parser, so each value must be a
plain `key: value` line. A key written any other way is reported, not skipped.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys

# Lockfiles to check besides those of the Xcode projects each workflow names in project-name.
WORKFLOWS: tuple[tuple[str, tuple[str, ...]], ...] = (
    (".github/workflows/release.yml", ()),
    (".github/workflows/release-punkto.yml", ("packages/Punkto/Package.resolved",)),
)

XCODE_LOCKFILE = "project.xcworkspace/xcshareddata/swiftpm/Package.resolved"

SHA256_RE = re.compile(r"[0-9a-fA-F]{64}")
VERSION_RE = re.compile(r"\d+(?:\.\d+)*(?:[-+][0-9A-Za-z.-]+)?")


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


def read_workflow_values(root: Path, workflow_rel: str, key: str, errors: list[str]) -> list[tuple[int, int, str]]:
    """Each `key: value` line as (line, line of the mapping it is in, value).

    A mapping is the nearest line above with less indentation, or 0 at the top level.
    Empty values are kept, so the caller can report them.
    """
    path = root / workflow_rel
    if not path.is_file():
        raise ValueError(f"missing workflow file: {path}")
    plain = re.compile(rf"^\s*{re.escape(key)}:\s*(.*?)\s*$")
    anywhere = re.compile(rf"(?<![\w-]){re.escape(key)}[\"']?\s*:")
    found: list[tuple[int, int, str]] = []
    enclosing: list[tuple[int, int]] = []
    for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        text = line.lstrip(" ")
        if not text or text.startswith("#"):
            continue
        indent = len(line) - len(text)
        while enclosing and enclosing[-1][0] >= indent:
            enclosing.pop()
        mapping = enclosing[-1][1] if enclosing else 0
        enclosing.append((indent, lineno))
        match = plain.match(line)
        if match:
            found.append((lineno, mapping, _parse_yaml_scalar(match.group(1))))
        elif anywhere.search(line.split(" #", 1)[0]):
            errors.append(
                f"{workflow_rel}:{lineno} has {key} in a form the check can't read; "
                f"write it on its own line as {key}: <value>"
            )
    return found


def read_resolved_sparkle_version(root: Path, resolved_rel: str) -> str:
    path = root / resolved_rel
    if not path.is_file():
        raise ValueError(f"missing Package.resolved: {resolved_rel}")
    data = json.loads(path.read_text(encoding="utf-8"))
    if isinstance(data, dict) and isinstance(data.get("object"), dict):
        # Version 1 nests the pins under object and names them by package.
        data = data["object"]
    pins = data.get("pins") if isinstance(data, dict) else None
    if isinstance(pins, list):
        for pin in pins:
            if not isinstance(pin, dict):
                continue
            name = pin.get("identity") or pin.get("package")
            state = pin.get("state")
            if isinstance(name, str) and name.lower() == "sparkle" and isinstance(state, dict):
                version = state.get("version")
                if isinstance(version, str) and version:
                    return version
    raise ValueError(f"missing sparkle pin version in {resolved_rel}")


def release_lockfiles(root: Path, workflow_rel: str, extra: tuple[str, ...], errors: list[str]) -> list[str]:
    lockfiles: list[str] = []
    for lineno, _, project in read_workflow_values(root, workflow_rel, "project-name", errors):
        if not project.endswith(".xcodeproj"):
            errors.append(f"{workflow_rel}:{lineno} has project-name {project!r}, not an .xcodeproj path")
            continue
        lockfiles.append(f"{project}/{XCODE_LOCKFILE}")
    lockfiles.extend(extra)
    if not lockfiles:
        errors.append(f"{workflow_rel} names no project-name or lockfile to check Sparkle against")
    return list(dict.fromkeys(lockfiles))


def pair_pins(
    workflow_rel: str, versions: list[tuple[int, int, str]], shas: list[tuple[int, int, str]], errors: list[str]
) -> list[tuple[tuple[int, str], tuple[int, str]]]:
    """Each sparkle-version with the sparkle-sha256 in its mapping, as ((line, version), (line, sha256))."""
    mappings: dict[int, dict[str, tuple[int, str]]] = {}
    for key, entries in (("sparkle-version", versions), ("sparkle-sha256", shas)):
        for lineno, mapping, value in entries:
            mappings.setdefault(mapping, {}).setdefault(key, (lineno, value))
    pairs: list[tuple[tuple[int, str], tuple[int, str]]] = []
    for pins in mappings.values():
        version, sha = pins.get("sparkle-version"), pins.get("sparkle-sha256")
        if version and sha:
            pairs.append((version, sha))
        elif version:
            errors.append(
                f"{workflow_rel}:{version[0]} has sparkle-version without a sparkle-sha256 in the same mapping"
            )
        elif sha:
            errors.append(f"{workflow_rel}:{sha[0]} has sparkle-sha256 without a sparkle-version in the same mapping")
    return pairs


def check_root(root: Path) -> list[str]:
    errors: list[str] = []
    # Each Sparkle version, the sha256 values pinned with it and where.
    sha_pins: dict[str, list[tuple[str, str]]] = {}
    for workflow_rel, extra_lockfiles in WORKFLOWS:
        try:
            wf_versions = read_workflow_values(root, workflow_rel, "sparkle-version", errors)
            wf_shas = read_workflow_values(root, workflow_rel, "sparkle-sha256", errors)
            lockfiles = release_lockfiles(root, workflow_rel, extra_lockfiles, errors)
        except (OSError, ValueError) as exc:
            errors.append(str(exc))
            continue
        if not wf_versions and not wf_shas:
            errors.append(f"missing sparkle-version and sparkle-sha256 in {workflow_rel}")
        for lineno, _, wf_ver in wf_versions:
            if not wf_ver:
                errors.append(f"{workflow_rel}:{lineno} has an empty sparkle-version")
            elif not VERSION_RE.fullmatch(wf_ver):
                errors.append(
                    f"{workflow_rel}:{lineno} has sparkle-version {wf_ver!r}; "
                    "write sparkle-version as a plain version, like 2.10.1"
                )
        for lineno, _, sha in wf_shas:
            if not sha:
                errors.append(f"{workflow_rel}:{lineno} has an empty sparkle-sha256")
            elif not SHA256_RE.fullmatch(sha):
                errors.append(f"{workflow_rel}:{lineno} has sparkle-sha256 {sha!r}, not 64 hex characters")
        for (_, wf_ver), (sha_line, sha) in pair_pins(workflow_rel, wf_versions, wf_shas, errors):
            if VERSION_RE.fullmatch(wf_ver) and SHA256_RE.fullmatch(sha):
                sha_pins.setdefault(wf_ver, []).append((f"{workflow_rel}:{sha_line}", sha.lower()))
        for resolved_rel in lockfiles:
            try:
                res_ver = read_resolved_sparkle_version(root, resolved_rel)
            except (OSError, ValueError) as exc:
                errors.append(str(exc))
                continue
            for lineno, _, wf_ver in wf_versions:
                if VERSION_RE.fullmatch(wf_ver) and wf_ver != res_ver:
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
        description=(
            "Check that release workflow sparkle-version values match Package.resolved, and that "
            "sparkle-sha256 values are well-formed and consistent across workflows."
        )
    )
    parser.add_argument("--root", default=".", help="Repository root directory.")
    args = parser.parse_args()

    errors = check_root(Path(args.root).resolve())
    if errors:
        for err in errors:
            print(f"error: {err}", file=sys.stderr)
        return 1
    print(
        "OK: release workflow Sparkle versions match Package.resolved, and sha256 values are "
        "well-formed and consistent across workflows."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
