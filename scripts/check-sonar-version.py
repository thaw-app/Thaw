#!/usr/bin/env python3
"""Check that sonar.projectVersion in sonar-project.properties matches the app's MARKETING_VERSION.

SonarQube Cloud labels each analysis with sonar.projectVersion. Nothing set it when the
app's version changed, so it stayed at 3.0.0-alpha.16 through the 3.0 releases. Every
MARKETING_VERSION in Thaw.xcodeproj must be the same, and sonar.projectVersion must equal it.
"""
from __future__ import annotations

import argparse
from pathlib import Path
import re
import sys

PROPERTIES = "sonar-project.properties"
PROJECT = "Thaw.xcodeproj/project.pbxproj"

PROPERTY_RE = re.compile(r"^\s*sonar\.projectVersion\s*[=:]\s*(.*?)\s*$")
MARKETING_RE = re.compile(r"^\s*MARKETING_VERSION\s*=\s*\"?([^\";]*)\"?\s*;")


def read_sonar_versions(path: Path) -> list[tuple[int, str]]:
    """Each sonar.projectVersion line as (line, value). Comment lines are skipped."""
    found: list[tuple[int, str]] = []
    for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if line.lstrip().startswith(("#", "!")):
            continue
        match = PROPERTY_RE.match(line)
        if match:
            found.append((lineno, match.group(1)))
    return found


def read_marketing_versions(path: Path) -> dict[str, list[int]]:
    """Each MARKETING_VERSION value with the lines that set it."""
    versions: dict[str, list[int]] = {}
    for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        match = MARKETING_RE.match(line)
        if match:
            versions.setdefault(match.group(1).strip(), []).append(lineno)
    return versions


def check_root(root: Path) -> list[str]:
    errors: list[str] = []
    properties, project = root / PROPERTIES, root / PROJECT
    for path, rel in ((properties, PROPERTIES), (project, PROJECT)):
        if not path.is_file():
            errors.append(f"missing {rel}")
    if errors:
        return errors

    marketing = read_marketing_versions(project)
    if not marketing:
        errors.append(f"{PROJECT} sets no MARKETING_VERSION")
    elif len(marketing) > 1:
        listed = ", ".join(f"{version!r} on line {lines[0]}" for version, lines in marketing.items())
        errors.append(f"{PROJECT} sets more than one MARKETING_VERSION: {listed}")

    sonar = read_sonar_versions(properties)
    if not sonar:
        errors.append(f"{PROPERTIES} sets no sonar.projectVersion")
    elif len(sonar) > 1:
        errors.append(f"{PROPERTIES} sets sonar.projectVersion on lines {', '.join(str(n) for n, _ in sonar)}")

    if len(marketing) == 1 and len(sonar) == 1:
        (app_version,) = marketing
        lineno, sonar_version = sonar[0]
        if not app_version:
            errors.append(f"{PROJECT}:{marketing[app_version][0]} sets an empty MARKETING_VERSION")
        if not sonar_version:
            errors.append(f"{PROPERTIES}:{lineno} sets an empty sonar.projectVersion")
        if app_version and sonar_version and sonar_version != app_version:
            errors.append(
                f"{PROPERTIES}:{lineno} has sonar.projectVersion {sonar_version!r}, "
                f"but {PROJECT} has MARKETING_VERSION {app_version!r}"
            )
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description="Check that sonar.projectVersion matches MARKETING_VERSION.")
    parser.add_argument("--root", default=".", help="Repository root directory.")
    args = parser.parse_args()

    errors = check_root(Path(args.root).resolve())
    if errors:
        for err in errors:
            print(f"error: {err}", file=sys.stderr)
        return 1
    print("OK: sonar.projectVersion matches MARKETING_VERSION.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
