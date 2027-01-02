// Which packages under packages/ the app uses, read from the Xcode project, the package
// manifests, the app's tests and its links, so a new package needs no entry anywhere.
//
//   git diff --name-only --no-renames origin/development...HEAD | node scripts/app-packages.ts
//     Prints the changed paths without those of packages the app doesn't use. A path it
//     can't place stays in.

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

/** A Swift file's source without its comment lines. */
export const codeOf = (path: string): string => readFileSync(join(ROOT, path), "utf8").replace(/^\s*\/\/.*$/gm, "");

/** The package a path belongs to, when it has a manifest and a name affected-packages.sh can read. */
export function packageOf(path: string): string | undefined {
  const name = /^packages\/(\w+)\//.exec(path)?.[1];
  return name && existsSync(join(ROOT, "packages", name, "Package.swift")) ? name : undefined;
}

/** A package and every package that depends on it. */
export function withDependents(name: string): string[] {
  const script = join(ROOT, "scripts/affected-packages.sh");
  return execFileSync("sh", [script], { input: `packages/${name}/Package.swift\n`, encoding: "utf8" })
    .split("\n")
    .filter(Boolean);
}

const packagesNamed = (text: string): string[] => [...text.matchAll(NAMED_PACKAGE)].map(([, name]) => name);

/** The packages an app test reads the source of. */
export function packagesReadByTests(): Set<string> {
  const tests = trackedFiles("ThawTests").filter((path) => path.endsWith(".swift"));
  return new Set(tests.flatMap((path) => packagesNamed(codeOf(path))));
}

/** The app's links to a package's files, each with the package it reaches. */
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

// import.meta.main is missing before Node 24.2, where this would print nothing and CI would skip the build.
if (process.argv[1] && realpathSync(process.argv[1]) === import.meta.filename) {
  const used = usedPaths(readFileSync(0, "utf8").split("\n").filter(Boolean));
  if (used.length > 0) console.log(used.join("\n"));
}
