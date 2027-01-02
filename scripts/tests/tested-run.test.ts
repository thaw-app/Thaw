import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { createServer } from "node:http";
import type { AddressInfo } from "node:net";
import { join } from "node:path";
import { test } from "node:test";
import { promisify } from "node:util";

const SCRIPT = join(import.meta.dirname, "../tested-run.ts");

const artifact = (id: number, changes: { expired?: boolean; fork?: boolean } = {}) => ({
  expired: changes.expired ?? false,
  workflow_run: { id, repository_id: 1, head_repository_id: changes.fork ? 2 : 1 },
});

const RUNS: Record<string, unknown> = {
  "runs/1": { conclusion: "success" },
  "runs/2": { conclusion: "failure" },
  "runs/3": { conclusion: null },
};

async function testedRun(artifacts: unknown[] | undefined): Promise<string> {
  const answers: Record<string, unknown> = { ...RUNS, "artifacts?per_page=100&name=coverage-abc": artifacts && { artifacts } };
  const server = createServer((request, response) => {
    const answer = answers[request.url!.replace("/repos/thaw-app/Thaw/actions/", "")];
    response.writeHead(answer === undefined ? 404 : 200).end(JSON.stringify(answer ?? {}));
  });
  await new Promise<void>((ready) => server.listen(0, "127.0.0.1", ready));
  const env = {
    ...process.env,
    GITHUB_API_URL: `http://127.0.0.1:${(server.address() as AddressInfo).port}`,
    GITHUB_REPOSITORY: "thaw-app/Thaw",
    GITHUB_TOKEN: "token",
  };
  try {
    return (await promisify(execFile)("node", [SCRIPT, "coverage-abc"], { env })).stdout.trim();
  } finally {
    server.close();
  }
}

test("finds the passing run that tested the code", async () => {
  assert.equal(await testedRun([artifact(2), artifact(3), artifact(1)]), "1");
});

test("finds none without a passing run of this repository that still has its coverage", async () => {
  for (const artifacts of [[], [artifact(2)], [artifact(3)], [artifact(1, { expired: true })], [artifact(1, { fork: true })]]) {
    assert.equal(await testedRun(artifacts), "", JSON.stringify(artifacts));
  }
});

test("fails when GitHub doesn't answer, so CI runs everything", async () => {
  await assert.rejects(testedRun(undefined), /name=coverage-abc: 404/);
});
