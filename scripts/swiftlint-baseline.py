#!/usr/bin/env python3
"""Keep .swiftlint.baseline from growing.

Usage:
    scripts/swiftlint-baseline.py check OLD NEW [RENAMES]
    scripts/swiftlint-baseline.py update CURRENT FRESH [RENAMES]

SwiftLint matches a baseline entry by its message, which holds the measured
size ("currently spans 77 lines"), so shrinking a grandfathered file or
function fails lint just like growing it. `update` replaces CURRENT with FRESH
(a `swiftlint lint --write-baseline` run) when FRESH only removes entries or
lowers their sizes, and keeps the old entry wherever nothing but its line
number changed. `check` fails when NEW adds an entry or raises a size
compared with OLD, which catches a baseline raised by hand.

RENAMES, from `git diff --name-status -M --diff-filter=R`, lists files that
moved. An OLD entry for a moved file counts under the file's new path, so it
can follow the file but still can't grow. In a moved file, a source line is
compared without its access modifiers, which a move into a package can add.
"""

import copy
import json
import re
import sys
from collections import Counter, defaultdict

RULES = {
    "cyclomatic_complexity",
    "file_length",
    "function_body_length",
    "nesting",
    "type_body_length",
}


def load(path):
    with open(path, encoding="utf-8") as handle:
        return json.load(handle)


def load_renames(path):
    renames = {}
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            if not line.strip():
                continue
            fields = line.rstrip("\n").split("\t")
            if len(fields) != 3 or not re.fullmatch(r"R\d*", fields[0]):
                raise SystemExit(f"error: not a rename from git diff --name-status: {line.rstrip()}")
            renames[fields[1]] = fields[2]
    return renames


def moved(entries, renames):
    result = []
    for entry in entries:
        file = entry["violation"]["location"]["file"]
        if file in renames:
            entry = copy.deepcopy(entry)
            entry["violation"]["location"]["file"] = renames[file]
        result.append(entry)
    return result


def size(entry):
    numbers = re.findall(r"\d+", entry["violation"]["reason"])
    return int(numbers[-1]) if numbers else 0


def without_access(text):
    return re.sub(r"\b(?:open|public|package|internal)\s+", "", text)


def grouped(entries, moved_files=frozenset()):
    # Line numbers move with every edit, so an entry is its file, rule and source line.
    groups = defaultdict(list)
    for entry in entries:
        violation = entry["violation"]
        file, text = violation["location"]["file"], entry.get("text", "")
        if file in moved_files:
            text = without_access(text)
        key = (file, violation["ruleIdentifier"], text)
        groups[key].append(size(entry))
    return {key: sorted(sizes, reverse=True) for key, sizes in groups.items()}


def keep_unchanged(old, new):
    # A fresh run renumbers entries of files nobody touched; keep the old entry when only its line moved.
    # Exact matches are claimed first so two fresh entries never take the same old line.
    unclaimed = Counter(line_key(entry) for entry in old)
    exact = []
    for entry in new:
        exact.append(unclaimed[line_key(entry)] > 0)
        unclaimed[line_key(entry)] -= exact[-1]
    pool = defaultdict(list)
    for entry in old:
        if unclaimed[line_key(entry)] > 0:
            unclaimed[line_key(entry)] -= 1
            pool[entry_key(entry)].append(entry)
    return [
        pool[entry_key(entry)].pop(0) if not is_exact and pool[entry_key(entry)] else entry
        for entry, is_exact in zip(new, exact)
    ]


def entry_key(entry):
    violation = entry["violation"]
    return (violation["location"]["file"], violation["ruleIdentifier"], entry.get("text", ""), violation["reason"])


def line_key(entry):
    return (*entry_key(entry), entry["violation"]["location"].get("line"))


def growth(old, new, moved_files=frozenset()):
    problems = []
    for entry in new:
        rule = entry["violation"]["ruleIdentifier"]
        if rule not in RULES:
            problems.append(f"{entry['violation']['location']['file']}: {rule} can't be baselined")
    old_groups = grouped(old, moved_files)
    for key, sizes in grouped(new, moved_files).items():
        file, rule, text = key
        before = old_groups.get(key, [])
        label = f"{file}: {rule} at `{text.strip()}`"
        if len(sizes) > len(before):
            problems.append(f"{label} is new")
            continue
        for now, was in zip(sizes, before):
            if now > was:
                problems.append(f"{label} grew from {was} to {now}")
    return problems


def main(argv):
    if len(argv) not in {4, 5} or argv[1] not in {"check", "update"}:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    command, old_path, new_path = argv[1:4]
    old, new = load(old_path), load(new_path)
    renames = load_renames(argv[4]) if len(argv) == 5 else {}
    old = moved(old, renames)
    problems = growth(old, new, frozenset(renames.values()))
    if problems:
        print("error: the SwiftLint baseline can only shrink:", file=sys.stderr)
        for problem in problems:
            print(f"  {problem}", file=sys.stderr)
        return 1
    if command == "update":
        new = keep_unchanged(old, new)
        # A stable order keeps the next update's diff to the entries that changed.
        new.sort(key=lambda entry: (
            entry["violation"]["location"]["file"],
            entry["violation"]["location"].get("line") or 0,
            entry["violation"]["ruleIdentifier"],
        ))
        with open(old_path, "w", encoding="utf-8") as handle:
            json.dump(new, handle, indent=1, sort_keys=True, ensure_ascii=False)
            handle.write("\n")
        print(f"Baseline updated: {len(old)} entries before, {len(new)} now.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
