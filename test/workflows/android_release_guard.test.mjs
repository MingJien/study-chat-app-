import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

const workflow = readFileSync(new URL('../../.github/workflows/android-release.yml', import.meta.url), 'utf8');

test('branch pushes cannot trigger signed Android release', () => {
  const trigger = workflow.split(/^permissions:/m)[0];
  assert.match(trigger, /tags:\s*\n\s*- 'v\*\.\*\.\*'/);
  assert.doesNotMatch(trigger, /branches:\s*\[fix-syterm\]/);
  assert.match(workflow, /if: github\.event_name == 'workflow_dispatch' \|\| startsWith\(github\.ref, 'refs\/tags\/v'\)/);
});
