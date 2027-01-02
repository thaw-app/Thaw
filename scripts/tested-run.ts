// Prints the passing run that uploaded a coverage artifact, or nothing. ci.yml names it after
// the code it tested, so a merge of the same code can use it.
//
//   GITHUB_TOKEN=... GITHUB_REPOSITORY=owner/name node scripts/tested-run.ts <artifact name>

interface Artifact {
  expired: boolean;
  workflow_run: { id: number; repository_id: number; head_repository_id: number };
}

const { GITHUB_API_URL = "https://api.github.com", GITHUB_REPOSITORY, GITHUB_TOKEN } = process.env;

async function get<Answer>(path: string): Promise<Answer> {
  const response = await fetch(`${GITHUB_API_URL}/repos/${GITHUB_REPOSITORY}/actions/${path}`, {
    headers: { Accept: "application/vnd.github+json", Authorization: `Bearer ${GITHUB_TOKEN}` },
    signal: AbortSignal.timeout(20_000),
  });
  if (!response.ok) throw new Error(`${path}: ${response.status}`);
  return (await response.json()) as Answer;
}

async function testedRun(name: string): Promise<number | undefined> {
  const { artifacts } = await get<{ artifacts: Artifact[] }>(`artifacts?per_page=100&name=${encodeURIComponent(name)}`);
  for (const { expired, workflow_run: run } of artifacts) {
    // A fork's pull request can change ci.yml and upload anything under this name.
    if (expired || run.head_repository_id !== run.repository_id) continue;
    if ((await get<{ conclusion: string | null }>(`runs/${run.id}`)).conclusion === "success") return run.id;
  }
  return undefined;
}

const [name] = process.argv.slice(2);
if (!name || !GITHUB_REPOSITORY || !GITHUB_TOKEN) throw new Error("usage: tested-run.ts <artifact name>, with GITHUB_REPOSITORY and GITHUB_TOKEN set");
const run = await testedRun(name);
if (run !== undefined) console.log(run);
