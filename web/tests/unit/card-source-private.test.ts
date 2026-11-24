import { expect, it } from 'vitest';
import { withWorkspaceFields } from '@shared/fixtures/workspace-fields';
import { createHours } from '../../src/data/hours';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo } from '../../src/data/repo';

// Which side read a rule card is a setting of this device, not text a person typed, so it stays out of the private
// table that the send check reads.
it('keeps the card source marker out of the private table and still reads it back', async () => {
  const store = createMemoryOwnerStore('accounts/cards');
  const repo = createRepo({ store, now: () => '2026-11-23T12:00:00.000Z' });
  await repo.createWorkspace(withWorkspaceFields({ name: 'My job' }));
  const hours = createHours(repo, store, () => '2026-11-23T12:00:00.000Z');
  const card = { topic: 'breaks' as const, quote: 'A 30 minute break after 5 hours.', source_name: 'Practice terms' };
  await hours.putCards([card], ['card-one'], 'device');
  await hours.putCards([card], ['card-two'], 'cloud');

  const privateRows = await store.all<unknown>('private');
  expect(privateRows.filter(({ key }) => key.includes('/cards/'))).toEqual([]);
  const sources = Object.fromEntries((await hours.read()).cards.map((c) => [c.id, c.readSource]));
  expect(sources).toEqual({ 'card-one': 'device', 'card-two': 'cloud' });
});
