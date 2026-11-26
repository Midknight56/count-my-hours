import { expect, it, afterEach } from 'vitest';
import { withWorkspaceFields } from '@shared/fixtures/workspace-fields';
import type { DeviceOnlyText } from '@shared/logic/ruleCheck';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo } from '../../src/data/repo';
import { replay } from '../../src/data/journal';
import { createMemoryRemote } from '../../src/data/syncRemote';
import { boot, openGate, stop } from './app/boot';

const privateFields = {
  own_name: 'Alba Example', employer_name: 'Example Employer', name_on_schedule: 'Shift Alias',
  stub_text: 'Private Stub Original', schedule_text: 'Private Schedule Original',
};
const modules = import.meta.glob<{
  previewShiftCloud: (line: string, today: string, data: DeviceOnlyText) => { line: string; date: string; weekday: string } | null;
  readShiftCloud: (line: string, today: string, zone: string, data: DeviceOnlyText,
    approval: { line: string; date: string; weekday: string } | null) => Promise<unknown>;
}>('../../src/logic/addShift.ts');

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

it('writes private workspace fields to the device without sending them in a sync payload', async () => {
  const store = createMemoryOwnerStore('accounts/private');
  const repo = createRepo({ store });
  await repo.createWorkspace(withWorkspaceFields({ name: 'My job', ...privateFields }));
  const memory = createMemoryRemote();
  const bodies: unknown[] = [];
  await replay(store, { ...memory, apply: (...args) => {
    bodies.push(args[2]);
    return memory.apply(...args);
  } }, { canSync: () => true });
  expect(bodies).toHaveLength(1);
  for (const [key, value] of Object.entries(privateFields)) {
    expect(JSON.stringify(bodies)).not.toContain(key);
    expect(JSON.stringify(bodies)).not.toContain(value);
    expect(JSON.stringify(await store.all('records'))).toContain(value);
  }
});

it('pulls from the account when the workspace holds private fields', async () => {
  const store = createMemoryOwnerStore('accounts/private-pull');
  const repo = createRepo({ store });
  await repo.createWorkspace(withWorkspaceFields({ name: 'My job', ...privateFields }));
  const memory = createMemoryRemote();
  await replay(store, memory, { canSync: () => true });
  const local = await store.all('records');
  await repo.pullChildren(memory);
  expect(await store.all('records')).toEqual(local);
  expect(JSON.stringify([...memory.docs])).not.toContain(privateFields.own_name);
});

it('sends only the shown clean F1 line after approval', async () => {
  const load = modules['../../src/logic/addShift.ts'];
  expect(load, 'F1 cloud preview and send are missing').toBeTypeOf('function');
  const { previewShiftCloud, readShiftCloud } = await load!();
  core = await boot('&device=unavailable');
  await openGate(core);
  const line = Object.values(privateFields).slice(0, 3).join(' ') + ' worked 9 to 5';
  const today = '2026-11-09';
  const preview = previewShiftCloud(line, today, privateFields);
  expect(preview).toMatchObject({ line: 'worked 9 to 5' });
  await readShiftCloud(line, today, 'UTC', privateFields, null);
  expect(core.app.demo!.calls).toHaveLength(0);
  for (const source of [privateFields.stub_text, privateFields.schedule_text]) {
    expect(previewShiftCloud(line + ' ' + source, today, privateFields)).toBeNull();
  }
  await readShiftCloud(line, today, 'UTC', privateFields, preview);
  const cloud = core.app.demo!.calls.filter(({ source }) => source === 'cloud');
  expect(cloud).toHaveLength(1);
  expect(cloud[0]!.prompt).toContain(preview!.line);
  for (const value of Object.values(privateFields)) expect(cloud[0]!.prompt).not.toContain(value);
});
