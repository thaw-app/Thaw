// Checks the area rules in pr-metadata.yml against the files in the repository.
// Fails when a rule matches nothing, or when an app folder gets no label and isn't listed here.

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";

interface AreaRule {
  label: string;
  prefixes?: string[];
  paths?: string[];
  patterns?: RegExp[];
}

const WORKFLOW = ".github/workflows/pr-metadata.yml";
const APP_FILE = /^(?:Thaw|packages|targets)\//;

// Shared code with no area of its own. A new folder goes here or in a rule.
const WITHOUT_AREA = new Set([
  "Thaw/App",
  "Thaw/Environment",
  "Thaw/Modules",
  "Thaw/Panels/ControlCenterIcon.swift",
  "Thaw/Panels/Palette",
  "Thaw/Panels/PopoverAnchor.swift",
  "Thaw/Panels/Search",
  "Thaw/RecordingWatch",
  "Thaw/Resources",
  "Thaw/System",
  "Thaw/UI",
  "Thaw/Utilities",
  "packages/Fuzzing",
  "packages/ThawConcurrency",
  "packages/ThawExtras",
  "packages/ThawModuleKit",
  "targets/ThawControls",
]);

function readRules(): AreaRule[] {
  const workflow = readFileSync(WORKFLOW, "utf8");
  const block = /area-rules: \|\n([\s\S]*?\n {12}\])/.exec(workflow);
  if (!block) throw new Error(`no area-rules block in ${WORKFLOW}`);
  const rules: (Omit<AreaRule, "patterns"> & { patterns?: string[] })[] = JSON.parse(block[1]);
  return rules.map((rule) => ({ ...rule, patterns: rule.patterns?.map((pattern) => new RegExp(pattern, "i")) }));
}

/** The same matching as thaw-app/org-ci's pr-metadata action. */
function matches(rule: AreaRule, path: string): boolean {
  return (
    (rule.prefixes ?? []).some((prefix) => path.startsWith(prefix)) ||
    (rule.paths ?? []).includes(path) ||
    (rule.patterns ?? []).some((pattern) => pattern.test(path))
  );
}

/** The folders above a file, shortest first: Thaw/Panels, Thaw/Panels/Search. */
function foldersAbove(path: string): string[] {
  const parts = path.split("/").slice(0, -1);
  return parts.slice(1).map((_, index) => parts.slice(0, index + 2).join("/"));
}

const files = execFileSync("git", ["ls-files", "-z"], { encoding: "utf8", maxBuffer: 64 << 20 })
  .split("\0")
  .filter(Boolean);
const rules = readRules();

const unused = rules.filter((rule) => !files.some((file) => matches(rule, file)));
const uncovered = new Set<string>();
for (const file of files) {
  const folders = foldersAbove(file);
  if (!APP_FILE.test(file) || folders.length === 0) continue;
  if ([...folders, file].some((path) => WITHOUT_AREA.has(path))) continue;
  if (!rules.some((rule) => matches(rule, file))) uncovered.add(folders.slice(0, 2).at(-1)!);
}

const problems = [
  ...unused.map((rule) => `The rule for "${rule.label}" matches no file.`),
  ...[...uncovered].map((folder) => `${folder} has no area label. Add it to a rule in ${WORKFLOW}, or to WITHOUT_AREA here.`),
];
for (const problem of problems) console.error(`::error file=${WORKFLOW}::${problem}`);
if (problems.length > 0) process.exit(1);
console.log(`${rules.length} area rules cover every app folder.`);
