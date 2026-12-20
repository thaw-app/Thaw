#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd -P)
CHECK="$ROOT/scripts/check-sonar-version.py"

# Fixture repositories only: ci.yml runs the check on the repository itself.
python3 - "$CHECK" <<'PY'
import pathlib, subprocess, sys, tempfile

check_script = sys.argv[1]

PROPERTIES = "sonar-project.properties"
PROJECT = "Thaw.xcodeproj/project.pbxproj"

def properties(*lines: str) -> str:
    """sonar.projectKey is line 1, so the given lines start at line 2."""
    return "sonar.projectKey=thaw-app_Thaw\n" + "".join(f"{line}\n" for line in lines)

def project(*versions: str) -> str:
    return "".join(f"\t\t\t\tMARKETING_VERSION = {version};\n" for version in versions)

def tree(overrides: dict) -> dict:
    files = {
        PROPERTIES: properties("sonar.projectVersion = 3.0.1"),
        PROJECT: project('"3.0.1"', '"3.0.1"', "3.0.1"),
    }
    files.update(overrides)
    return files

# (name, files to replace or None to remove, the expected error or errors in order, or None for a pass)
CASES = [
    ("matching versions", {}, None),
    ("no spaces around the equals sign", {PROPERTIES: properties("sonar.projectVersion=3.0.1")}, None),
    ("a commented-out older version",
     {PROPERTIES: properties("# sonar.projectVersion = 3.0.0", "sonar.projectVersion = 3.0.1")}, None),
    ("the Sonar version behind the app",
     {PROPERTIES: properties("sonar.projectVersion = 3.0.0-alpha.16")},
     f"{PROPERTIES}:2 has sonar.projectVersion '3.0.0-alpha.16', but {PROJECT} has MARKETING_VERSION '3.0.1'"),
    ("a pre-release app version",
     {PROJECT: project('"3.1.0-beta.1"'), PROPERTIES: properties("sonar.projectVersion = 3.1.0-beta.1")}, None),
    ("targets on different versions",
     {PROJECT: project('"3.0.1"', '"3.0.2"')},
     f"{PROJECT} sets more than one MARKETING_VERSION: '3.0.1' on line 1, '3.0.2' on line 2"),
    ("no sonar.projectVersion",
     {PROPERTIES: properties("sonar.projectName = Thaw")},
     f"{PROPERTIES} sets no sonar.projectVersion"),
    ("sonar.projectVersion set twice",
     {PROPERTIES: properties("sonar.projectVersion = 3.0.1", "sonar.projectVersion = 3.0.1")},
     f"{PROPERTIES} sets sonar.projectVersion on lines 2, 3"),
    ("both versions empty",
     {PROJECT: project('""'), PROPERTIES: properties("sonar.projectVersion =")},
     (f"{PROJECT}:1 sets an empty MARKETING_VERSION", f"{PROPERTIES}:2 sets an empty sonar.projectVersion")),
    ("an empty Sonar version", {PROPERTIES: properties("sonar.projectVersion =")},
     f"{PROPERTIES}:2 sets an empty sonar.projectVersion"),
    ("no MARKETING_VERSION", {PROJECT: project()}, f"{PROJECT} sets no MARKETING_VERSION"),
    ("no properties file", {PROPERTIES: None}, f"missing {PROPERTIES}"),
    ("no project file", {PROJECT: None}, f"missing {PROJECT}"),
]

for name, overrides, expected in CASES:
    with tempfile.TemporaryDirectory() as tmp:
        base = pathlib.Path(tmp)
        for rel, text in tree(overrides).items():
            if text is not None:
                (base / rel).parent.mkdir(parents=True, exist_ok=True)
                (base / rel).write_text(text, encoding="utf-8")
        res = subprocess.run([sys.executable, check_script, "--root", str(base)], capture_output=True, text=True)
    errors = [line for line in res.stderr.splitlines() if line.startswith("error: ")]
    wanted = (expected,) if isinstance(expected, str) else expected or ()
    assert (
        res.returncode == (1 if wanted else 0)
        and len(errors) == len(wanted)
        and all(text in error for text, error in zip(wanted, errors))
    ), f"{name}: expected errors containing {list(wanted)}, got {res.returncode}: {res.stderr}"

print(f"PASS: test-check-sonar-version.sh ({len(CASES)} scenarios)")
PY
