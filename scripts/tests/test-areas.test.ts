import assert from "node:assert/strict";
import { after, test } from "node:test";
import { FixtureRepository, manifest } from "./fixture.ts";

const FILES: Record<string, string> = {
  "Thaw/Items/Item.swift": "@preconcurrency import NovelKit",
  "Thaw/Items/Shared.swift": "",
  "Thaw/Panels/Bar.swift": "import struct NovelUI.Bar",
  "Thaw/UI/Font.swift": "import CommonKit",
  "ThawTests/Items/ItemTests.swift": "struct ItemTests { @Test func a() { Clock().wait(); _ = PanelTests.entry } }",
  "ThawTests/Items/Shared.swift": "struct SharedTests { @Test func a() {} }",
  "ThawTests/Panels/PanelTests.swift": "@MainActor\nstruct PanelTests { static let entry = World(); @Test func a() {} }",
  "ThawTests/Panels/WorldTests.swift": "@Suite(\"World\") package struct World { @Test func a() {} }",
  "ThawTests/Panels/PrivateTests.swift": "private struct Item {}\nstruct PrivateTests { @Test func a() {} }",
  "ThawTests/Settings/PaneTests.swift": "// See PrivateTests.\n// import NovelKit\nstruct PaneTests { @Test func a() { [1].sole() } }",
  "ThawTests/Settings/GuardTests.swift": "struct GuardTests { @Test func a() { RepositorySource.lines(\"packages/Bundled/Sources\") } }",
  "ThawTests/MenuBar/SoleTests.swift": "struct SoleTests { @Test func a() {} }\npackage extension Collection {\n    package func sole() {}\n}",
  "ThawTests/Novel/NovelTests.swift": "struct NovelTests { @Test func a() {} }",
  "ThawTests/Utilities/Clock.swift": "struct Clock {}",
  "packages/Novel/Package.swift": manifest("NovelKit", "Beneath"),
  "packages/Common/Package.swift": manifest("CommonKit"),
  "packages/Beneath/Package.swift": manifest("BeneathKit"),
  "packages/Screen/Package.swift": manifest("NovelUI", "Novel"),
  "packages/Bundled/Package.swift": manifest("Bundled"),
  "packages/Unused/Package.swift": manifest("Unused"),
  "packages/Symlinked/Package.swift": manifest("Symlinked"),
  "packages/Symlinked/Sources/A.swift": "",
  "packages/Odd/Package.swift": "let package = Package(name: name, targets: [.target(name: name)])",
};

const repository = new FixtureRepository(["test-areas.ts", "app-packages.ts", "affected-packages.sh"], FILES, {
  "Thaw/Onboarding/A.swift": "../../packages/Symlinked/Sources/A.swift",
});

after(() => repository.remove());

const affected = (...paths: string[]): string => repository.run("test-areas.ts", ["affected"], `${paths.join("\n")}\n`);
const excluded = (...areas: string[]): string[] => repository.run("test-areas.ts", ["excluded", ...areas]).split(" ").filter(Boolean).sort();

test("a change needs the areas of the folders it touches", () => {
  assert.equal(affected("Thaw/Items/Item.swift"), "items");
  assert.equal(affected("Thaw/Panels/ThawBar/Bar.swift", "Thaw/Items/Gone.swift"), "items panels");
  assert.equal(affected("targets/MenuBarCaptureService/main.swift"), "items");
});

test("shared code, an unknown path or no path needs every area", () => {
  for (const path of ["Thaw/UI/Font.swift", "Thaw/Novel/A.swift", "Thaw/Layout/A.swift", "packages/Gone/Sources/A.swift", "scripts/lint.sh"]) {
    assert.equal(affected("Thaw/Items/Item.swift", path), "all", path);
  }
  assert.equal(affected(), "all");
});

test("a package needs the areas that import it, link it, or import a package built on it", () => {
  assert.equal(affected("packages/Screen/Sources/NovelUI/A.swift"), "panels");
  assert.equal(affected("packages/Novel/Sources/NovelKit/A.swift"), "items panels");
  assert.equal(affected("packages/Beneath/Package.swift"), "items panels");
  assert.equal(affected("packages/Symlinked/Sources/A.swift"), "settings");
});

test("a package shared code imports, or nothing does, needs every area", () => {
  assert.equal(affected("packages/Common/Sources/A.swift"), "all");
  assert.equal(affected("packages/Unused/Sources/A.swift"), "all");
});

test("a package only a guard reads needs one area, since every area runs the guards", () => {
  assert.equal(affected("packages/Bundled/Sources/A.swift"), "rest");
});

test("a manifest it can't read stops it", () => {
  assert.throws(() => affected("packages/Odd/Sources/A.swift"), /can't read the targets/);
});

test("a changed test needs its own area, or every area when others build it", () => {
  assert.equal(affected("ThawTests/Settings/PaneTests.swift"), "settings");
  assert.equal(affected("ThawTests/Novel/NovelTests.swift"), "rest");
  for (const path of ["Utilities/Clock", "Panels/PanelTests", "Settings/GuardTests", "Items/Removed"]) {
    assert.equal(affected(`ThawTests/${path}.swift`), "all", path);
  }
});

test("an area keeps its tests, every helper and guard, and the files they use", () => {
  assert.deepEqual(excluded("items"), ["NovelTests.swift", "PaneTests.swift", "PrivateTests.swift", "SoleTests.swift"]);
  assert.deepEqual(excluded("rest"), ["ItemTests.swift", "PaneTests.swift", "PanelTests.swift", "PrivateTests.swift", "SoleTests.swift", "WorldTests.swift"]);
  assert.ok(!excluded("settings").includes("SoleTests.swift"));
});

test("a name the app also uses is never left out, and all leaves out nothing", () => {
  assert.ok(!excluded("rest").includes("Shared.swift"));
  assert.deepEqual(excluded("all"), []);
});

test("every test file is in an area", () => {
  const leftOut = ["items", "settings", "menubar", "panels", "rest"].map((area) => new Set(excluded(area)));
  for (const path of Object.keys(FILES).filter((file) => file.startsWith("ThawTests/"))) {
    const name = path.slice(path.lastIndexOf("/") + 1);
    assert.ok(leftOut.some((names) => !names.has(name)), path);
  }
});

test("an area that doesn't exist is refused", () => {
  assert.throws(() => excluded("item"), /not item/);
  assert.throws(() => excluded(), /name areas from/);
});
