#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd -P)
CHECK="$ROOT/scripts/check-sparkle-version.py"

# Fixture repositories only: ci.yml runs the check on the repository itself.
python3 - "$CHECK" <<'PY'
import pathlib, subprocess, sys, tempfile

check_script = sys.argv[1]

SHA = "1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27"
OTHER_SHA = "c2bf58aa8387266ac179357b1415d6f2635f044da8be41042af32425dae6da0c"
RELEASE = ".github/workflows/release.yml"
RELEASE_PUNKTO = ".github/workflows/release-punkto.yml"
THAW_PROJECT = "Thaw.xcodeproj"
PUNKTO_PROJECT = "packages/Punkto/App/Punkto.xcodeproj"
XCODE_LOCKFILE = "project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
PUNKTO_APP_LOCK = f"{PUNKTO_PROJECT}/{XCODE_LOCKFILE}"

def workflow(project: str, *lines: str) -> str:
    """project-name is line 1, so the given lines start at line 2. A "with:" line starts another mapping."""
    return f"      project-name: {project}\n" + "".join(
        "    with:\n" if line == "with:" else f"      {line}\n" for line in lines
    )

def resolved(version: str) -> str:
    return '{"pins":[{"identity":null,"state":null},{"identity":"sparkle","state":{"version":"%s"}}]}\n' % version

def tree(overrides: dict) -> dict:
    files = {
        RELEASE: workflow(THAW_PROJECT, 'sparkle-version: "2.10.1"', f"sparkle-sha256: {SHA}"),
        RELEASE_PUNKTO: workflow(PUNKTO_PROJECT, 'sparkle-version: "2.10.1"', f"sparkle-sha256: {SHA}"),
        f"{THAW_PROJECT}/{XCODE_LOCKFILE}": resolved("2.10.1"),
        "packages/Punkto/Package.resolved": resolved("2.10.1"),
        PUNKTO_APP_LOCK: resolved("2.10.1"),
    }
    files.update(overrides)
    return files

# (name, files to replace or None to remove, the expected error or errors in order, or None for a pass)
CASES = [
    ("matching pins", {}, None),
    ("release.yml behind its lockfile",
     {RELEASE: workflow(THAW_PROJECT, 'sparkle-version: "2.10.0"', f"sparkle-sha256: {SHA}")},
     f"mismatch: {RELEASE}:2 has '2.10.0', but {THAW_PROJECT}/{XCODE_LOCKFILE} pins '2.10.1'"),
    ("a second mapping behind",
     {RELEASE: workflow(THAW_PROJECT, 'sparkle-version: "2.10.1"', f"sparkle-sha256: {SHA}",
                        "with:", 'sparkle-version: "2.10.0"', f"sparkle-sha256: {SHA}")},
     f"{RELEASE}:5 has '2.10.0'"),
    ("an expression as the version",
     {RELEASE: workflow(THAW_PROJECT, "sparkle-version: ${{ inputs.sparkle_version }}", f"sparkle-sha256: {SHA}")},
     RELEASE + ":2 has sparkle-version '${{ inputs.sparkle_version }}'; write sparkle-version as a plain version"),
    ("a folded sparkle-version",
     {RELEASE: workflow(THAW_PROJECT, "sparkle-version: >-", "  2.10.1", f"sparkle-sha256: {SHA}")},
     f"{RELEASE}:2 has sparkle-version '>-'; write sparkle-version as a plain version"),
    ("a sparkle-version list item",
     {RELEASE: workflow(THAW_PROJECT, 'sparkle-version: "2.10.1"', f"sparkle-sha256: {SHA}",
                        '- sparkle-version: "2.9.0"')},
     f"{RELEASE}:4 has sparkle-version in a form the check can't read"),
    ("a sparkle-version in an inline mapping",
     {RELEASE: workflow(THAW_PROJECT, 'sparkle-version: "2.10.1"', f"sparkle-sha256: {SHA}",
                        'with: { sparkle-version: "2.9.0" }')},
     f"{RELEASE}:4 has sparkle-version in a form the check can't read"),
    ("no Sparkle pins",
     {RELEASE: workflow(THAW_PROJECT)},
     f"missing sparkle-version and sparkle-sha256 in {RELEASE}"),
    ("the Punkto app project's lockfile moved on",
     {PUNKTO_APP_LOCK: resolved("2.11.0")},
     f"{RELEASE_PUNKTO}:2 has '2.10.1', but {PUNKTO_APP_LOCK} pins '2.11.0'"),
    ("the Punkto app project has no lockfile",
     {PUNKTO_APP_LOCK: None},
     f"missing Package.resolved: {PUNKTO_APP_LOCK}"),
    ("a version-1 lockfile behind",
     {PUNKTO_APP_LOCK: '{"object":{"pins":[{"package":"Sparkle","state":{"version":"2.10.0"}}]},'
                       '"version":1}\n'},
     f"{RELEASE_PUNKTO}:2 has '2.10.1', but {PUNKTO_APP_LOCK} pins '2.10.0'"),
    ("a sha256 one character short",
     {RELEASE: workflow(THAW_PROJECT, 'sparkle-version: "2.10.1"', f"sparkle-sha256: {SHA[:-1]}")},
     f"{RELEASE}:3 has sparkle-sha256 '{SHA[:-1]}', not 64 hex characters"),
    ("one version with two sha256 values",
     {RELEASE_PUNKTO: workflow(PUNKTO_PROJECT, 'sparkle-version: "2.10.1"', f"sparkle-sha256: {OTHER_SHA}")},
     f"Sparkle '2.10.1' has different sparkle-sha256 values: {RELEASE}:3 has {SHA}, {RELEASE_PUNKTO}:3 has {OTHER_SHA}"),
    ("an empty sparkle-version in a second mapping",
     {RELEASE: workflow(THAW_PROJECT, 'sparkle-version: "2.10.1"', f"sparkle-sha256: {SHA}",
                        "with:", 'sparkle-version: ""', f"sparkle-sha256: {SHA}")},
     f"{RELEASE}:5 has an empty sparkle-version"),
    ("an empty sparkle-sha256",
     {RELEASE: workflow(THAW_PROJECT, 'sparkle-version: "2.10.1"', "sparkle-sha256:")},
     f"{RELEASE}:3 has an empty sparkle-sha256"),
    ("no sparkle-sha256",
     {RELEASE: workflow(THAW_PROJECT, 'sparkle-version: "2.10.1"')},
     f"{RELEASE}:2 has sparkle-version without a sparkle-sha256 in the same mapping"),
    ("a sparkle-version and a sparkle-sha256 in different mappings",
     {RELEASE: workflow(THAW_PROJECT, 'sparkle-version: "2.10.1"', "with:", f"sparkle-sha256: {SHA}")},
     (f"{RELEASE}:2 has sparkle-version without a sparkle-sha256 in the same mapping",
      f"{RELEASE}:4 has sparkle-sha256 without a sparkle-version in the same mapping")),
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

print(f"PASS: test-check-sparkle-version.sh ({len(CASES)} scenarios)")
PY
