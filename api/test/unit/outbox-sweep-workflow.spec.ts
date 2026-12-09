import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

/**
 * DI-1: the scheduled sweep reports what happened without printing anything sensitive.
 *
 * The workflow step is executed here as it is written in the YAML, against a stub `curl`, so these
 * tests cover the shell the runner will actually run. They cannot cover GitHub's own scheduling,
 * the real endpoint, or message delivery.
 */
const repoRoot = join(__dirname, '..', '..', '..');
const workflowPath = join(repoRoot, '.github', 'workflows', 'outbox-sweep.yml');
const SECRET = 'c'.repeat(40);
const BASE = 'https://api.example.test';

const workflow = readFileSync(workflowPath, 'utf8');

/** The body of the step's `run: |` block, dedented, exactly as the runner would hand it to bash. */
function extractRunBlock(yaml: string): string {
  const lines = yaml.split('\n');
  const start = lines.findIndex((line) => /^\s*run: \|\s*$/.test(line));
  if (start === -1) throw new Error('outbox-sweep.yml has no literal run block');
  const runIndent = (/^(\s*)/.exec(lines[start] ?? '')?.[1] ?? '').length;
  const body: string[] = [];
  for (let i = start + 1; i < lines.length; i += 1) {
    const line = lines[i] ?? '';
    if (line.trim() === '') {
      body.push('');
      continue;
    }
    const indent = (/^(\s*)/.exec(line)?.[1] ?? '').length;
    if (indent <= runIndent) break;
    body.push(line);
  }
  while (body.length > 0 && (body[body.length - 1] ?? '').trim() === '') body.pop();
  const nonEmpty = body.filter((line) => line.trim() !== '');
  if (nonEmpty.length === 0) throw new Error('the run block is empty');
  const indent = Math.min(...nonEmpty.map((line) => (/^(\s*)/.exec(line)?.[1] ?? '').length));
  return `${body.map((line) => line.slice(indent)).join('\n')}\n`;
}

const script = extractRunBlock(workflow);

/** Stands in for curl: records the call and replays the canned answer from the environment. */
const stubCurl = `#!/usr/bin/env bash
printf '%s\\n' "$*" >> "$STUB_LOG"
out=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    -w|-H|-X|--max-time) shift 2 ;;
    *) shift ;;
  esac
done
if [ -n "$out" ]; then printf '%s' "\${STUB_BODY:-}" > "$out"; fi
if [ -n "\${STUB_STDERR:-}" ]; then printf '%s\\n' "$STUB_STDERR" >&2; fi
printf '%s' "\${STUB_CODE:-200}"
exit "\${STUB_RC:-0}"
`;

interface Run {
  readonly status: number;
  readonly stdout: string;
  readonly stderr: string;
  readonly summary: string;
  readonly calls: string;
}

function run(env: Record<string, string>): Run {
  const dir = mkdtempSync(join(tmpdir(), 'outbox-sweep-'));
  try {
    const bin = join(dir, 'bin');
    mkdirSync(bin);
    writeFileSync(join(bin, 'curl'), stubCurl, { mode: 0o755 });
    writeFileSync(join(dir, 'sweep.sh'), script);
    const summaryPath = join(dir, 'summary.md');
    const logPath = join(dir, 'calls.log');
    const res = spawnSync('bash', [join(dir, 'sweep.sh')], {
      cwd: dir,
      encoding: 'utf8',
      env: {
        PATH: `${bin}:/usr/bin:/bin`,
        HOME: dir,
        GITHUB_STEP_SUMMARY: summaryPath,
        STUB_LOG: logPath,
        ...env,
      },
    });
    const read = (path: string): string => {
      try {
        return readFileSync(path, 'utf8');
      } catch {
        return '';
      }
    };
    return {
      status: res.status ?? -1,
      stdout: res.stdout,
      stderr: res.stderr,
      summary: read(summaryPath),
      calls: read(logPath),
    };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

/** Nothing the step prints may carry the secret, the Authorization header or the response body. */
function expectNoLeak(result: Run, ...forbidden: string[]): void {
  const everything = [result.stdout, result.stderr, result.summary].join('\n');
  expect(everything).not.toContain(SECRET);
  expect(everything).not.toContain('Bearer');
  for (const text of forbidden) expect(everything).not.toContain(text);
}

const okEnv = {
  API_BASE_URL: BASE,
  CRON_SECRET: SECRET,
  STUB_CODE: '200',
  STUB_BODY: '{"sent":7,"passes":3}',
};

describe('outbox-sweep workflow: operational contract preserved', () => {
  it('keeps the schedule, manual dispatch, permissions, concurrency and timeout', () => {
    expect(workflow).toMatch(
      /^on:\n {2}schedule:\n {4}- cron: '\*\/5 \* \* \* \*'\n {2}workflow_dispatch: \{\}$/m,
    );
    expect(workflow).toMatch(/^permissions: \{\}$/m);
    expect(workflow).toMatch(
      /^concurrency:\n {2}group: outbox-sweep\n {2}cancel-in-progress: false$/m,
    );
    expect(workflow).toMatch(/^ {4}runs-on: ubuntu-latest$/m);
    expect(workflow).toMatch(/^ {4}timeout-minutes: 3$/m);
  });
  it('still makes one plain HTTPS call: no extra action, no checkout, no credential', () => {
    expect(workflow).not.toMatch(/^\s*uses:/m);
    expect(workflow).not.toMatch(/^\s*with:/m);
    expect((workflow.match(/^\s*- name:/gm) ?? []).length).toBe(1);
    expect(script).toContain('-X POST');
    expect(script).toContain('--max-time 60');
    expect(script).toContain('-H "Authorization: Bearer $CRON_SECRET"');
    expect(script).toContain('"$API_BASE_URL/internal/outbox/drain"');
  });
  it('takes the endpoint and the secret from the repository secrets only', () => {
    expect(workflow).toContain('API_BASE_URL: ${{ secrets.API_BASE_URL }}');
    expect(workflow).toContain('CRON_SECRET: ${{ secrets.CRON_SECRET }}');
  });
});

describe('outbox-sweep workflow: configuration state', () => {
  it('reports NOT_CONFIGURED and sends nothing when API_BASE_URL is missing', () => {
    const r = run({ CRON_SECRET: SECRET, STUB_CODE: '200', STUB_BODY: '{"sent":7,"passes":3}' });
    expect(r.status).toBe(0);
    expect(r.stdout).toContain('state=NOT_CONFIGURED');
    expect(r.stdout).toContain('drain_executed=false');
    expect(r.stdout).toContain('missing=API_BASE_URL');
    expect(r.summary).toContain('NOT_CONFIGURED');
    expect(r.summary).toContain('| Drain request executed | no |');
    expect(r.summary).toContain('API_BASE_URL');
    expect(r.calls).toBe('');
    expectNoLeak(r);
  });
  it('reports NOT_CONFIGURED when CRON_SECRET is missing', () => {
    const r = run({ API_BASE_URL: BASE, STUB_CODE: '200', STUB_BODY: '{"sent":7,"passes":3}' });
    expect(r.status).toBe(0);
    expect(r.stdout).toContain('missing=CRON_SECRET');
    expect(r.summary).toContain('CRON_SECRET');
    expect(r.calls).toBe('');
    expectNoLeak(r);
  });
  it('names both secrets when neither is set', () => {
    const r = run({});
    expect(r.status).toBe(0);
    expect(r.stdout).toContain('missing=API_BASE_URL, CRON_SECRET');
    expect(r.summary).toContain('API_BASE_URL, CRON_SECRET');
    expect(r.calls).toBe('');
    expectNoLeak(r);
  });
  it('does not present a skipped execution as a successful drain', () => {
    const r = run({});
    expect(r.summary).toContain('| Drain request executed | no |');
    expect(r.summary).not.toContain('SUCCEEDED');
    expect(r.stdout).not.toContain('state=SUCCEEDED');
  });
});

describe('outbox-sweep workflow: executed drain', () => {
  it('reports the counts on a 200 and succeeds', () => {
    const r = run(okEnv);
    expect(r.status).toBe(0);
    expect(r.stdout).toContain('state=SUCCEEDED');
    expect(r.stdout).toContain('drain_executed=true');
    expect(r.stdout).toContain('status=200');
    expect(r.stdout).toContain('sent=7');
    expect(r.stdout).toContain('passes=3');
    expect(r.summary).toContain('SUCCEEDED');
    expect(r.summary).toContain('| Drain request executed | yes |');
    expect(r.summary).toContain('| HTTP status | 200 |');
    expect(r.summary).toContain('| Messages sent | 7 |');
    expect(r.summary).toContain('| Worker passes | 3 |');
    expect(r.calls).toContain(`${BASE}/internal/outbox/drain`);
    expect(r.calls).toContain(`Authorization: Bearer ${SECRET}`);
    expect(r.calls).toContain('--max-time 60');
    expectNoLeak(r);
  });
  it('accepts counts that come with other fields', () => {
    const r = run({ ...okEnv, STUB_BODY: '{"sent":0,"passes":1,"note":"ok"}' });
    expect(r.status).toBe(0);
    expect(r.stdout).toContain('sent=0');
    expect(r.stdout).toContain('passes=1');
    expect(r.summary).toContain('| Messages sent | 0 |');
  });
  it('fails on a non-200 response and does not echo the body', () => {
    const body = '{"error":"smtp rejected customer@example.test"}';
    const r = run({ ...okEnv, STUB_CODE: '503', STUB_BODY: body });
    expect(r.status).toBe(1);
    expect(r.stdout).toContain('state=FAILED');
    expect(r.stdout).toContain('status=503');
    expect(r.summary).toContain('FAILED');
    expect(r.summary).toContain('| HTTP status | 503 |');
    expect(r.summary).toContain('| Drain request executed | yes |');
    expectNoLeak(r, 'smtp rejected', 'customer@example.test');
  });
  it('fails when the request never completes and reports the curl exit code only', () => {
    const detail = 'curl: (7) Failed to connect to api.example.test port 443';
    const r = run({ ...okEnv, STUB_CODE: '000', STUB_RC: '7', STUB_STDERR: detail, STUB_BODY: '' });
    expect(r.status).toBe(1);
    expect(r.stdout).toContain('state=REQUEST_FAILED');
    expect(r.stdout).toContain('curl_exit=7');
    expect(r.summary).toContain('REQUEST_FAILED');
    expect(r.summary).toContain('curl exit 7');
    expectNoLeak(r, 'Failed to connect');
  });
  it('keeps a 200 successful but flags a body without the expected counts', () => {
    const body = '<html>gateway</html>';
    const r = run({ ...okEnv, STUB_BODY: body });
    expect(r.status).toBe(0);
    expect(r.stdout).toContain('state=INVALID_RESPONSE');
    expect(r.summary).toContain('INVALID_RESPONSE');
    expect(r.summary).toContain('| Messages sent | unknown |');
    expectNoLeak(r, 'gateway');
  });
  it('does not read counts out of a body whose values are not numbers', () => {
    const r = run({ ...okEnv, STUB_BODY: '{"sent":"7","passes":"3"}' });
    expect(r.stdout).toContain('state=INVALID_RESPONSE');
    expect(r.stdout).not.toContain('sent=7');
    expect(r.summary).toContain('| Worker passes | unknown |');
  });
  it('treats an empty 200 body as an unrecognised response', () => {
    const r = run({ ...okEnv, STUB_BODY: '' });
    expect(r.status).toBe(0);
    expect(r.stdout).toContain('state=INVALID_RESPONSE');
    expectNoLeak(r);
  });
});
