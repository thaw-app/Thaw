import { execFileSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";

const SCRIPTS = resolve(import.meta.dirname, "..");

/** A throwaway repository with the given files and links, and a copy of some of this one's scripts. */
export class FixtureRepository {
  readonly #root = mkdtempSync(join(tmpdir(), "thaw-scripts-"));

  constructor(scripts: string[], files: Record<string, string>, links: Record<string, string> = {}) {
    for (const [path, source] of Object.entries(files)) {
      mkdirSync(join(this.#root, dirname(path)), { recursive: true });
      writeFileSync(join(this.#root, path), source);
    }
    for (const [path, target] of Object.entries(links)) {
      mkdirSync(join(this.#root, dirname(path)), { recursive: true });
      symlinkSync(target, join(this.#root, path));
    }
    mkdirSync(join(this.#root, "scripts"));
    for (const script of scripts) copyFileSync(join(SCRIPTS, script), join(this.#root, "scripts", script));
    execFileSync("git", ["init", "-q"], { cwd: this.#root });
    execFileSync("git", ["add", "-A"], { cwd: this.#root });
  }

  run(script: string, args: string[] = [], input = ""): string {
    const command = [join(this.#root, "scripts", script), ...args];
    return execFileSync("node", command, { input, encoding: "utf8", stdio: "pipe" }).trim();
  }

  remove(): void {
    rmSync(this.#root, { recursive: true, force: true });
  }
}

/** A package manifest with one target and local dependencies. */
export function manifest(target: string, ...dependencies: string[]): string {
  const packages = dependencies.map((name) => `.package(path: "../${name}")`).join(", ");
  return `let package = Package(name: "Any", dependencies: [${packages}], targets: [.target(name: "${target}"), .testTarget(name: "${target}Tests")])`;
}
