// Prints the changed paths without those of packages the app doesn't use. A path it can't place stays in.
//
//   git diff --name-only --no-renames origin/development...HEAD | node scripts/app-packages.ts

import { execFileSync } from "node:child_process";
import { existsSync, lstatSync, readFileSync, realpathSync } from "node:fs";
import { join, relative, resolve } from "node:path";

const ROOT = realpathSync(resolve(import.meta.dirname, ".."));
const PROJECT = "Thaw.xcodeproj/project.pbxproj";
const NAMED_PACKAGE = /\bpackages\/(\w+)/g;

export const trackedFiles = (...folders: string[]): string[] =>
  execFileSync("git", ["ls-files", "-z", "--", ...folders], { cwd: ROOT, encoding: "utf8", maxBuffer: 64 << 20 })
    .split("\0")
    .filter((path) => path !== "" && existsSync(join(ROOT, path)));

export const codeOf = (path: string): string => readFileSync(join(ROOT, path), "utf8").replace(/^\s*\/\/.*$/gm, "");

// affected-packages.sh reads only names made of word characters.
export function packageOf(path: string): string | undefined {
  const name = /^packages\/(\w+)\//.exec(path)?.[1];
  return name && existsSync(join(ROOT, "packages", name, "Package.swift")) ? name : undefined;
}

export function withDependents(name: string): string[] {
  const script = join(ROOT, "scripts/affected-packages.sh");
  return execFileSync("sh", [script], { input: `packages/${name}/Package.swift\n`, encoding: "utf8" })
    .split("\n")
    .filter(Boolean);
}

const packagesNamed = (text: string): string[] => [...text.matchAll(NAMED_PACKAGE)].map(([, name]) => name);

export function packagesReadByTests(): Set<string> {
  const tests = trackedFiles("ThawTests").filter((path) => path.endsWith(".swift"));
  return new Set(tests.flatMap((path) => packagesNamed(codeOf(path))));
}

export function appLinks(): { link: string; name: string }[] {
  const links = trackedFiles("Thaw", "ThawTests", "targets").filter((path) => lstatSync(join(ROOT, path)).isSymbolicLink());
  return links.flatMap((link) => {
    const name = packageOf(relative(ROOT, realpathSync(join(ROOT, link))));
    return name ? [{ link, name }] : [];
  });
}

function usedPaths(paths: string[]): string[] {
  const inProject = new Set(packagesNamed(readFileSync(join(ROOT, PROJECT), "utf8")));
  const inApp = new Set([...packagesReadByTests(), ...appLinks().map(({ name }) => name)]);
  const isUsed = new Map<string, boolean>();
  return paths.filter((path) => {
    const name = packageOf(path);
    if (!name) return true;
    if (!isUsed.has(name)) {
      isUsed.set(name, inApp.has(name) || withDependents(name).some((dependent) => inProject.has(dependent)));
    }
    return isUsed.get(name);
  });
}

// Not import.meta.main: a Node without it would print nothing, and CI would skip the build.
if (process.argv[1] && realpathSync(process.argv[1]) === import.meta.filename) {
  const used = usedPaths(readFileSync(0, "utf8").split("\n").filter(Boolean));
  if (used.length > 0) console.log(used.join("\n"));
}
