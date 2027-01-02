import assert from "node:assert/strict";
import { after, test } from "node:test";
import { FixtureRepository, manifest } from "./fixture.ts";

const repository = new FixtureRepository(["app-packages.ts", "affected-packages.sh"], {
  "Thaw.xcodeproj/project.pbxproj": "relativePath = packages/Linked;",
  "ThawTests/KeysTests.swift": "// packages/Mentioned/\nlet source = \"packages/Read/Sources/Keys.swift\"",
  "packages/Linked/Package.swift": manifest("Linked", "Beneath"),
  "packages/Beneath/Package.swift": manifest("Beneath"),
  "packages/OtherApp/Package.swift": manifest("OtherApp", "Linked"),
  "packages/Read/Package.swift": manifest("Read"),
  "packages/Mentioned/Package.swift": manifest("Mentioned"),
  "packages/Symlinked/Package.swift": manifest("Symlinked"),
  "packages/Symlinked/Sources/A.swift": "",
}, { "Thaw/System/A.swift": "../../packages/Symlinked/Sources/A.swift" });

after(() => repository.remove());

const used = (...paths: string[]): string[] => repository.run("app-packages.ts", [], `${paths.join("\n")}\n`).split("\n").filter(Boolean);

test("keeps the packages the app uses, those beneath them, those its tests read and those it links a file of", () => {
  const paths = ["Linked", "Beneath", "Read", "Symlinked"].map((name) => `packages/${name}/Sources/A.swift`);
  assert.deepEqual(used(...paths), paths);
});

test("leaves out packages the app doesn't use", () => {
  assert.deepEqual(used("packages/OtherApp/Sources/A.swift", "packages/Mentioned/Package.swift"), []);
});

test("keeps every other path, and a package it can't place", () => {
  const paths = ["Thaw/Items/A.swift", "packages/Gone/Sources/A.swift", "packages/other-app/Package.swift", "packages/README.md"];
  assert.deepEqual(used(...paths), paths);
});
