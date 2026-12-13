import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const rules = JSON.parse(readFileSync(new URL('../../firebase/database.rules.json', import.meta.url))).rules;

test('TV1 saved contacts are private and cannot grant TV2 friendship', () => {
  assert.equal(rules['.read'], false);
  assert.equal(rules.userContacts.$uid['.read'], 'auth != null && auth.uid == $uid');
  assert.match(rules.userContacts.$uid.$contactUid['.write'], /auth.uid == \$uid/);
  assert.match(rules.userContacts.$uid.$contactUid['.write'], /\$contactUid != \$uid/);
  assert.ok(!Object.hasOwn(rules.userContacts, 'contacts'));
  assert.match(rules.contacts.$uid.$peer['.write'], /friends/);
  assert.equal(rules.profiles['.indexOn'], undefined);
  assert.equal(rules.profiles['.read'], undefined);
  assert.equal(rules.profiles.$uid['.read'], 'auth != null && auth.uid == $uid');
  assert.deepEqual(rules.publicProfiles['.indexOn'], ['displayName', 'publicId']);
  assert.equal(rules.publicProfiles['.read'], 'auth != null');
  assert.equal(rules.authEmail, undefined);
});

test('name validators remove all whitespace before requiring nonempty content', () => {
  assert.ok(!JSON.stringify(rules).includes('.trim('));
  for (const expression of [
    rules.profiles.$uid['.validate'],
    rules.profiles.$uid.displayName['.validate'],
    rules.publicProfiles.$uid.displayName['.validate'],
    rules.rooms.$roomId.roomName['.validate'],
  ]) {
    assert.doesNotMatch(expression, /\.matches\(/);
    assert.doesNotMatch(expression, /[\r\n]/, 'Rules expression must stay on one line');
    const match = expression.match(/(newData(?:\.child\('displayName'\))?\.val\(\)(?:\.replace\('(?:\\.|[^'])*', ''\))+\.length > 0)/);
    assert.ok(match, 'Expected RTDB replace-all chain with nonempty check');
    const replacements = [...match[1].matchAll(/\.replace\('((?:\\.|[^'])*)', ''\)/g)]
      .map(([, escaped]) => JSON.parse(`"${escaped}"`));
    assert.ok(replacements.every((character) => character.length === 1));
    const hasContent = (value) => replacements.reduce(
      (remaining, character) => remaining.split(character).join(''), value,
    ).length > 0;
    for (const value of ['', '  ', ' \t\r\n \t', '\u000b\u000c', '\u00a0', '\u1680',
      ...Array.from({ length: 11 }, (_, i) => String.fromCodePoint(0x2000 + i)),
      '\u2028\u2029\u202f\u205f\u3000\ufeff']) {
      assert.equal(hasContent(value), false, `Expected blank name: ${JSON.stringify(value)}`);
    }
    for (const value of ['Nguyễn An', ' \tNguyễn An ', '123']) {
      assert.equal(hasContent(value), true, `Expected nonblank name: ${JSON.stringify(value)}`);
    }
  }
});

test('legacy profile fields and photos remain accepted by shared rules', () => {
  assert.match(rules.profiles.$uid['.validate'], /\['uid','displayName'\]/);
  assert.match(rules.profiles.$uid.avatarId['.validate'], /avatar_\(/);
  assert.match(rules.profiles.$uid.avatarId['.validate'], /default/);
  assert.equal(rules.profiles.$uid.$other['.validate'], false);
  assert.match(rules.profilePhotos.$uid['.validate'], /length <= 140000/);
});


test('public profile projection is allowlisted and mirrored against postwrite canonical state', () => {
  for (const document of [rules, JSON.parse(readFileSync(new URL('../../lib/features/auth_contacts/integration/database.rules.json', import.meta.url))).rules]) {
    const canonical = document.profiles.$uid;
    const projection = document.publicProfiles.$uid;
    assert.equal(document.profiles['.read'], undefined);
    assert.equal(document.profiles['.indexOn'], undefined);
    assert.equal(canonical['.read'], 'auth != null && auth.uid == $uid');
    assert.deepEqual(Object.keys(projection).filter(key => !key.startsWith('.')).sort(), ['$other', 'avatarId', 'className', 'displayName', 'publicId', 'uid']);
    assert.equal(projection.$other['.validate'], false);
    assert.match(projection['.write'], /auth.uid == \$uid.*newData.exists\(\)/);
    assert.match(projection['.validate'], /newData.parent\(\).parent\(\).child\('profiles'\).child\(\$uid\)/);
    assert.match(canonical['.validate'], /newData.parent\(\).parent\(\).child\('publicProfiles'\).child\(\$uid\)/);
    for (const field of ['uid', 'displayName', 'avatarId', 'className', 'publicId']) {
      assert.ok(projection['.validate'].includes(`child('${field}').val()`));
      assert.ok(canonical['.validate'].includes(`child('${field}').val()`));
    }
  }
});
