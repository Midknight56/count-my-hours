import { afterEach, expect, it } from 'vitest';
import { features } from '../../src/ai/features';
import { boot, openGate, stop } from './app/boot';

const modules = import.meta.glob<{
  typedStub: (fields: { regular_hours: string; overtime_hours: string }) => { regular_minutes: number; overtime_minutes: number };
}>('../../src/logic/stub.ts');

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

it('keeps schedule and stub calls on device with cloud enabled and yes saved', async () => {
  core = await boot('&device=unavailable');
  await openGate(core);
  const ids = ['f2_schedule', 'f3_stub'];
  await core.saveConsent({ text_features: ids });
  for (const id of ids) {
    expect(features.find((feature) => feature.id === id), id).toMatchObject({ mode: 'ONLY_ON_DEVICE', deviceOnly: true });
    await core.app.hybrid.router.runChecked(id, { prompt: 'Private test source' }, { opts: { consentGiven: true } });
  }
  expect(core.app.demo!.calls.filter(({ source }) => source === 'cloud')).toHaveLength(0);
});

it('accepts typed stub hours without a model', async () => {
  const load = modules['../../src/logic/stub.ts'];
  expect(load, 'S08 typed fallback is missing').toBeTypeOf('function');
  const { typedStub } = await load!();
  expect(typedStub({ regular_hours: '32', overtime_hours: '0' })).toMatchObject({ regular_minutes: 1920, overtime_minutes: 0 });
});
