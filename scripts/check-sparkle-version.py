#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys

PAIRS: tuple[tuple[str, str], ...] = (
    (
        ".github/workflows/release.yml",
        "Thaw.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved",
    ),
    (
        ".github/workflows/release-punkto.yml",
        "packages/Punkto/Package.resolved",
    ),
)

WORKFLOW_VERSION_RE = re.compile(r'^\s*sparkle-version:\s*(.+?)\s*$')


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


def read_workflow_sparkle_versions(path: Path) -> list[tuple[int, str]]:
    if not path.is_file():
        raise ValueError(f"missing workflow file: {path}")
    found: list[tuple[int, str]] = []
    for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        match = WORKFLOW_VERSION_RE.match(line)
        if match:
            val = _parse_yaml_scalar(match.group(1))
            if val:
                found.append((lineno, val))
    if not found:
        raise ValueError(f"missing sparkle-version in {path}")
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


def check_root(root: Path) -> list[str]:
    errors: list[str] = []
    for workflow_rel, resolved_rel in PAIRS:
        try:
            wf_versions = read_workflow_sparkle_versions(root / workflow_rel)
            res_ver = read_resolved_sparkle_version(root / resolved_rel)
        except Exception as exc:
            errors.append(str(exc))
            continue
        for lineno, wf_ver in wf_versions:
            if wf_ver != res_ver:
                errors.append(
                    f"Sparkle version mismatch: {workflow_rel}:{lineno} has {wf_ver!r}, "
                    f"but {resolved_rel} pins {res_ver!r}"
                )
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Verify release workflow sparkle-version matches Package.resolved."
    )
    parser.add_argument("--root", default=".", help="Repository root directory.")
    args = parser.parse_args()

    errors = check_root(Path(args.root).resolve())
    if errors:
        for err in errors:
            print(f"error: {err}", file=sys.stderr)
        return 1
    print("OK: release workflow Sparkle versions match Package.resolved.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
