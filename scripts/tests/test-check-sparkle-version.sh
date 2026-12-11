#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd -P)
CHECK="$ROOT/scripts/check-sparkle-version.py"

python3 "$CHECK" --root "$ROOT" >/dev/null

python3 - "$CHECK" <<'PY'
import pathlib, subprocess, sys, tempfile

check_script = sys.argv[1]

def write_fixture(base: pathlib.Path, wf_body: str, resolved_json: str) -> None:
    wf_dir = base / ".github/workflows"
    wf_dir.mkdir(parents=True, exist_ok=True)
    (wf_dir / "release.yml").write_text(wf_body, encoding="utf-8")
    (wf_dir / "release-punkto.yml").write_text('      sparkle-version: "2.10.1"\n', encoding="utf-8")
    thaw_res = base / "Thaw.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    thaw_res.parent.mkdir(parents=True, exist_ok=True)
    thaw_res.write_text(resolved_json, encoding="utf-8")
    punkto_res = base / "packages/Punkto/Package.resolved"
    punkto_res.parent.mkdir(parents=True, exist_ok=True)
    punkto_res.write_text('{"pins":[{"identity":"sparkle","state":{"version":"2.10.1"}}]}\n', encoding="utf-8")

ok_resolved = '{"pins":[{"identity":null,"state":null},{"identity":"sparkle","state":{"version":"2.10.1"}}]}\n'

with tempfile.TemporaryDirectory() as tmp:
    p = pathlib.Path(tmp)
    write_fixture(p, '      sparkle-version: "2.10.0"\n', ok_resolved)
    res = subprocess.run([sys.executable, check_script, "--root", str(p)], capture_output=True, text=True)
    assert res.returncode != 0 and "mismatch" in res.stderr, f"expected mismatch failure, got: {res.returncode} {res.stderr}"

with tempfile.TemporaryDirectory() as tmp:
    p = pathlib.Path(tmp)
    write_fixture(p, '      sparkle-version: "2.10.1"\n      sparkle-version: "2.10.0"\n', ok_resolved)
    res = subprocess.run([sys.executable, check_script, "--root", str(p)], capture_output=True, text=True)
    assert res.returncode != 0 and ":2 has '2.10.0'" in res.stderr, f"expected second-line mismatch, got: {res.returncode} {res.stderr}"

with tempfile.TemporaryDirectory() as tmp:
    p = pathlib.Path(tmp)
    write_fixture(p, '      sparkle-version: ${{ inputs.sparkle_version }}\n', ok_resolved)
    res = subprocess.run([sys.executable, check_script, "--root", str(p)], capture_output=True, text=True)
    assert res.returncode != 0 and "${{ inputs.sparkle_version }}" in res.stderr, f"expected full expression in error, got: {res.returncode} {res.stderr}"

with tempfile.TemporaryDirectory() as tmp:
    p = pathlib.Path(tmp)
    write_fixture(p, "      # missing sparkle version\n", ok_resolved)
    res = subprocess.run([sys.executable, check_script, "--root", str(p)], capture_output=True, text=True)
    assert res.returncode != 0 and "missing sparkle-version" in res.stderr, f"expected missing failure, got: {res.returncode} {res.stderr}"

print("PASS: test-check-sparkle-version.sh (5/5 scenarios)")
PY
