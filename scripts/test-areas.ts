// The app's tests, in five areas, so a pull request builds and runs only those its change needs.
//
//   git diff --name-only --no-renames origin/development...HEAD | node scripts/test-areas.ts affected
//     Prints the areas the changed files need, or "all".
//   node scripts/test-areas.ts excluded items panels
//     Prints the test files those areas leave out, for Xcode's EXCLUDED_SOURCE_FILE_NAMES.
//     "all" leaves out none.

import { readFileSync } from "node:fs";
import { basename } from "node:path";
import { appLinks, codeOf, packageOf, packagesReadByTests, trackedFiles, withDependents } from "./app-packages.ts";

const AREAS = ["items", "settings", "menubar", "panels", "rest"] as const;
type Area = (typeof AREAS)[number];

const TESTS = "ThawTests/";

/**
 * The area of each folder in Thaw, ThawTests and targets. A change to any other folder needs
 * every area, and tests in any other folder are in the rest.
 */
const FOLDERS: Record<string, Area> = {
  Items: "items",
  MenuBarCaptureService: "items",
  Settings: "settings",
  Preferences: "settings",
  Onboarding: "settings",
  Profiles: "settings",
  MenuBar: "menubar",
  Input: "menubar",
  Environment: "menubar",
  Panels: "panels",
  Modules: "rest",
  RecordingWatch: "rest",
  ThawControls: "rest",
};

/** Folders only ThawTests has, whose tests cover Thaw/Panels. */
const TEST_ONLY_FOLDERS: Record<string, Area> = {
  Appearance: "panels",
  Layout: "panels",
  Search: "panels",
};

const DECLARATION = /^(?:@\w+(?:\(.*\))?\s+)*(?:(?:nonisolated|final|open|public|package|internal) )*(?:struct|class|enum|actor|protocol|typealias|func|let|var) (\w+)/gm;
const EXTENSION = /^(?:@\w+\s+)*(?:(?:nonisolated|public|package|internal) )*extension (\w+)[^{]*\{\n(.*?)^\}/gms;
const MEMBER = /^ {4}(?:@\w+\s+)*(?:(?:nonisolated|static|mutating|public|package|internal) )*(?:func|var|let|struct|class|enum) (\w+)/gm;
const IMPORT = /^\s*(?:@\w+(?:\(\w+\))?\s+)*(?:(?:public|package|internal|private|fileprivate) )?import (?:(?:struct|class|enum|protocol|typealias|func|let|var) )?(\w+)/gm;
const TARGET = /\.(\w*[tT]arget|macro)\(\s*(?:name:\s*"([^"]+)")?/g;

const isTestFile = (path: string): boolean => path.startsWith(TESTS) && path.endsWith(".swift");

/** The area of a path's folder, or undefined for a folder without one. */
function folderArea(path: string): Area | undefined {
  const [, folder] = /^(?:Thaw|ThawTests|targets)\/([^/]+)\//.exec(path) ?? [];
  const folders = path.startsWith(TESTS) ? { ...FOLDERS, ...TEST_ONLY_FOLDERS } : FOLDERS;
  return folder !== undefined && Object.hasOwn(folders, folder) ? folders[folder] : undefined;
}

/** The modules a package's targets build, which is what a file imports. */
function modulesOf(name: string): string[] {
  const targets = [...codeOf(`packages/${name}/Package.swift`).matchAll(TARGET)];
  if (targets.length === 0 || targets.some(([, , target]) => target === undefined)) {
    throw new Error(`can't read the targets in packages/${name}/Package.swift`);
  }
  return targets.filter(([, kind]) => kind !== "testTarget").map(([, , target]) => target.replace(/\W/g, "_"));
}

class TestFiles {
  readonly #words = new Map<string, Set<string>>();
  readonly #declaring = new Map<string, Set<string>>();
  readonly #helpers = new Set<string>();
  /** Tests that read the repository's own source, so any change can break them. */
  readonly #guards = new Set<string>();

  constructor(paths: string[], isShared: (path: string) => boolean) {
    const extended: { path: string; type: string; body: string }[] = [];
    for (const path of paths) {
      const code = codeOf(path);
      this.#words.set(path, new Set(code.match(/\w+/g)));
      for (const [, name] of code.matchAll(DECLARATION)) this.#declare(name, path);
      for (const [, type, body] of code.matchAll(EXTENSION)) extended.push({ path, type, body });
      if (!/@Test\b/.test(code) || isShared(path)) this.#helpers.add(path);
      else if (/\bRepositorySource\b|#filePath\b/.test(code)) this.#guards.add(path);
    }
    // What a test file adds to an app or system type, any other test file can call.
    for (const { path, type, body } of extended.filter((each) => !this.#declaring.has(each.type))) {
      for (const [, name] of body.matchAll(MEMBER)) this.#declare(name, path);
    }
  }

  #declare(name: string, path: string): void {
    this.#declaring.set(name, (this.#declaring.get(name) ?? new Set()).add(path));
  }

  isGuard(path: string): boolean {
    return this.#guards.has(path);
  }

  has(path: string): boolean {
    return this.#words.has(path);
  }

  /** The files these areas build: their own, the helpers and guards, and the ones those use. */
  neededBy(areas: Area[]): Set<string> {
    const isOwn = (path: string): boolean => areas.includes(folderArea(path) ?? "rest");
    const needed = new Set([...this.#words.keys()].filter((path) => isOwn(path) || this.#helpers.has(path) || this.#guards.has(path)));
    // A set visits what is added while it is walked, so this follows each file's own needs too.
    for (const path of needed) {
      for (const word of this.#words.get(path) ?? []) {
        for (const used of this.#declaring.get(word) ?? []) needed.add(used);
      }
    }
    return needed;
  }
}

class Changes {
  readonly #tests: TestFiles;
  #importers: Map<string, string[]> | undefined;

  constructor(tests: TestFiles) {
    this.#tests = tests;
  }

  /** The app and test files that import each module. */
  #importersByModule(): Map<string, string[]> {
    if (this.#importers) return this.#importers;
    const importers = new Map<string, string[]>();
    for (const path of trackedFiles("Thaw", "ThawTests", "targets").filter((file) => file.endsWith(".swift"))) {
      for (const [, module] of codeOf(path).matchAll(IMPORT)) {
        importers.set(module, [...(importers.get(module) ?? []), path]);
      }
    }
    this.#importers = importers;
    return importers;
  }

  /** The areas of the files that use a package, or a package built on it, or undefined for every one. */
  #areasForPackage(name: string): Area[] | undefined {
    const modules = withDependents(name).flatMap(modulesOf);
    const links = appLinks().filter((each) => each.name === name).map(({ link }) => link);
    const users = [...links, ...modules.flatMap((module) => this.#importersByModule().get(module) ?? [])];
    // Every area runs the guards, so a package only they read needs no area of its own.
    const others = users.filter((path) => !this.#tests.isGuard(path));
    if (others.length === 0) return users.length > 0 || packagesReadByTests().has(name) ? ["rest"] : undefined;
    const needed = new Set<Area>();
    for (const path of others) {
      const areas = this.#areasFor(path);
      if (!areas) return undefined;
      for (const area of areas) needed.add(area);
    }
    return [...needed];
  }

  /** The areas a changed test file needs, or undefined when other areas build it too. */
  #areasForTest(path: string): Area[] | undefined {
    if (!this.#tests.has(path)) return undefined;
    const area = folderArea(path) ?? "rest";
    const others = AREAS.filter((other) => other !== area);
    return this.#tests.neededBy(others).has(path) ? undefined : [area];
  }

  /** The areas a changed path needs, or undefined for every one. */
  #areasFor(path: string): Area[] | undefined {
    if (isTestFile(path)) return this.#areasForTest(path);
    const name = packageOf(path);
    if (name) return this.#areasForPackage(name);
    const area = folderArea(path);
    return area && [area];
  }

  affected(paths: string[]): Area[] {
    const areas = new Set<Area>();
    for (const path of paths) {
      const needed = this.#areasFor(path);
      if (!needed) return [...AREAS];
      for (const area of needed) areas.add(area);
    }
    return areas.size > 0 ? AREAS.filter((area) => areas.has(area)) : [...AREAS];
  }
}

function excluded(areas: Area[], tests: TestFiles, tracked: string[]): string[] {
  const needed = tests.neededBy(areas);
  return tracked.filter((path) => isTestFile(path) && !needed.has(path)).map((path) => basename(path));
}

function parseAreas(names: string[]): Area[] {
  if (names.length === 1 && names[0] === "all") return [...AREAS];
  const unknown = names.filter((name) => !AREAS.some((area) => area === name));
  if (names.length === 0 || unknown.length > 0) {
    const refused = unknown.length > 0 ? `; not ${unknown.join(", ")}` : "";
    throw new Error(`name areas from: ${AREAS.join(", ")}, or all${refused}`);
  }
  return AREAS.filter((area) => names.includes(area));
}

const [command, ...names] = process.argv.slice(2);
const tracked = trackedFiles();
const nameCount = new Map<string, number>();
for (const path of tracked) nameCount.set(basename(path), (nameCount.get(basename(path)) ?? 0) + 1);
// Xcode leaves files out by name, in every target, so a name another file shares stays in.
const tests = new TestFiles(tracked.filter(isTestFile), (path) => (nameCount.get(basename(path)) ?? 0) > 1);
if (command === "affected") {
  const areas = new Changes(tests).affected(readFileSync(0, "utf8").split("\n").filter(Boolean));
  console.log(areas.length === AREAS.length ? "all" : areas.join(" "));
} else if (command === "excluded") {
  console.log(excluded(parseAreas(names), tests, tracked).join(" "));
} else {
  throw new Error("usage: test-areas.ts affected | excluded <area>...");
}
