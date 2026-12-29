import assert from 'node:assert/strict';
import test from 'node:test';

import { auditSentence, auditTarget } from '../assets/audit-text.js';
import {
  bytes, duration, plural, relativeTime,
} from '../assets/format.js';

const NOW = Date.parse('2026-12-27T12:00:00Z');
const ago = (seconds) => relativeTime(new Date(NOW - seconds * 1000).toISOString(), NOW);

test('relative time', () => {
  assert.equal(ago(5), 'just now');
  assert.equal(ago(60), '1 minute ago');
  assert.equal(ago(59 * 60 + 40), '1 hour ago');
  assert.equal(ago(31 * 60), '31 minutes ago');
  assert.equal(ago(3 * 3600), '3 hours ago');
  assert.equal(ago(13 * 3600), '13 hours ago');
  assert.equal(ago(18 * 86400), '18 days ago');
  assert.equal(ago(29.7 * 86400), '1 month ago');
  assert.equal(ago(200 * 86400), '7 months ago');
  assert.equal(ago(366 * 86400), '1 year ago');
  assert.equal(ago(23.8 * 3600), '1 day ago');
  assert.equal(ago(-600), 'in 10 minutes');
  assert.equal(relativeTime(null, NOW), '');
  assert.equal(relativeTime('nonsense', NOW), '');
});

test('numbers in words', () => {
  assert.equal(duration(30), 'less than a minute');
  assert.equal(duration(90061), '1 day 1 hour');
  assert.equal(plural(1, 'user'), '1 user');
  assert.equal(plural(2, 'entry', 'entries'), '2 entries');
  assert.equal(bytes(0), '0 bytes');
  assert.match(bytes(1572864), /^1[.,]5 MB$/);
});

const sentence = (entry) => {
  const { before, target, after } = auditSentence(entry);
  return before + (target ? target.name ?? target.id : '') + after;
};

test('audit sentences', () => {
  assert.equal(sentence({ action: 'admin.user.disable', targetType: 'user', targetId: 'u1', outcome: 'success' }), 'disabled u1');
  assert.equal(sentence({
    action: 'admin.admin_user.role_change', targetType: 'admin_user', targetId: 'a2', actorAdminId: 'a1', outcome: 'success', metadataJson: '{"targetUsername":"sam","oldRole":"ops","newRole":"owner"}',
  }), 'changed the role of sam from Operations to Owner');
  assert.equal(sentence({ action: 'admin.session.revoke', targetType: 'admin_user', targetId: 'a1', actorAdminId: 'a1', outcome: 'success' }), 'ended their own sessions');
  assert.equal(sentence({ action: 'admin.user.disable', targetType: 'user', targetId: 'u1', outcome: 'failure' }), 'tried, without success: disabled u1');
  assert.equal(sentence({ action: 'admin.new_thing.done', outcome: 'success' }), 'did “new thing done”');
});

test('audit targets', () => {
  assert.deepEqual(auditTarget({ targetType: 'session', targetId: 's1', metadataJson: '{"userId":"u1"}' }), { kind: 'user', id: 'u1', name: null });
  assert.equal(auditTarget({ targetType: 'session', targetId: 's1', metadataJson: 'not json' }), null);
});
