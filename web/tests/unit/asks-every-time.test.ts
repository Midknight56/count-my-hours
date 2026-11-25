// No feature may skip the ask, so What goes up never offers "Do not ask again".
import { describe, expect, it } from 'vitest';
import { createManualSignal, createMemoryStore } from '@kit';
import { createFakeBackend } from '../../kit/testing';
import { features, modelTest } from '../../src/ai/features';
import { createHybrid } from '../../src/ai/hybrid';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';

describe('every feature asks every time', () => {
  it('says no to a standing yes for all six features, even after one is asked for', async () => {
    const owner = createMemoryOwnerStore('local/test');
    const hybrid = createHybrid({
      backend: createFakeBackend(), kv: createMemoryStore(), ask: async () => 'send' as const, owner: () => owner,
      signal: createManualSignal(true), deviceId: 'test',
      source: { fetchAndActivate: async () => true, getString: () => undefined, hasFetched: () => true },
      isCloudOn: () => true, hasStandingYes: () => true, handlers: {}, personalValues: () => [],
    });
    const ids = [...features, modelTest].map((f) => f.id);
    expect(ids).toHaveLength(6);
    for (const id of ids) {
      expect.soft(hybrid.preview.canRemember(id), id).toBe(false);
      await hybrid.preview.setDontAsk(id, true);
      expect.soft(hybrid.preview.dontAsk(id), `${id} saved yes`).toBe(false);
    }
  });

  it('does not let an old saved yes send a queued job that nobody pressed Send on', async () => {
    const owner = createMemoryOwnerStore('local/test');
    const ran: string[] = [];
    const hybrid = createHybrid({
      backend: createFakeBackend(), kv: createMemoryStore(), ask: async () => 'send' as const, owner: () => owner,
      signal: createManualSignal(true), deviceId: 'test',
      source: { fetchAndActivate: async () => true, getString: () => undefined, hasFetched: () => true },
      isCloudOn: () => true, hasStandingYes: () => true, personalValues: () => [],
      handlers: { f4_rules: async (job) => { ran.push(job.id); return 0; } },
    });
    await hybrid.queue.enqueue('f4_rules', 'f4_rules', { text: 'page' }, { private: true, bytes: 4 });
    await hybrid.queue.tick();
    expect(ran).toEqual([]);
    const sent = await hybrid.queue.enqueue('f4_rules', 'f4_rules', { text: 'page two' }, { private: true, bytes: 8, approved: true });
    await hybrid.queue.tick();
    expect(ran).toEqual([sent.id]);
  });
});
