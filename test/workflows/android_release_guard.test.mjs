import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

const workflow = readFileSync(new URL('../../.github/workflows/android-release.yml', import.meta.url), 'utf8');

function extractBlock(lines, headerRegex, indent) {
  const start = lines.findIndex((line) => headerRegex.test(line));
  assert.ok(start >= 0, `Missing block matching ${headerRegex}`);
  const block = [];
  for (let i = start + 1; i < lines.length; i++) {
    const line = lines[i];
    if (line.trim() !== '' && line.search(/\S/) <= indent) break;
    block.push(line);
  }
  return block.join('\n');
}

function assertReleaseWorkflowSafe(yaml) {
  const lines = yaml.replace(/\r\n/g, '\n').split('\n');
  const onLines = extractBlock(lines, /^on:\s*$/, 0).split('\n');
  const pushBlock = extractBlock(onLines, /^  push:\s*$/, 2);
  assert.match(pushBlock, /^    tags:\n      - 'v\*\.\*\.\*'/m, 'on.push must keep v*.*.* tag trigger');
  assert.doesNotMatch(pushBlock, /^\s*branches(?:-ignore)?:/m, 'on.push must not trigger on any branch push');

  const jobsLines = extractBlock(lines, /^jobs:\s*$/, 0).split('\n');
  const jobBlock = extractBlock(jobsLines, /^  build-and-release:\s*$/, 2);
  assert.match(
    jobBlock,
    /^    if: github\.event_name == 'workflow_dispatch' \|\| startsWith\(github\.ref, 'refs\/tags\/v'\)$/m,
    'build-and-release job must gate execution to workflow_dispatch or v* tags',
  );
}

test('branch pushes cannot trigger signed Android release', () => {
  assertReleaseWorkflowSafe(workflow);
});

test('guard rejects quoted or multiline branch triggers under on.push', () => {
  const quoted = workflow.replace(
    "      - 'v*.*.*'",
    "      - 'v*.*.*'\n    branches: ['fix-syterm']",
  );
  assert.throws(() => assertReleaseWorkflowSafe(quoted), /must not trigger on any branch push/);

  const multiline = workflow.replace(
    "      - 'v*.*.*'",
    "      - 'v*.*.*'\n    branches:\n      - main",
  );
  assert.throws(() => assertReleaseWorkflowSafe(multiline), /must not trigger on any branch push/);
});
