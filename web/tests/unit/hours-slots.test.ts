import { afterEach, expect, it } from 'vitest';
import { builtinNote, type Note, type SlotValues } from '@shared/logic/slots';
import { createMemoryOwnerStore, type OwnerStore } from '../../src/data/ownerStore';
import { boot, stop } from './app/boot';

const modules = import.meta.glob<{
  writeNote: (kind: 'short' | 'over') => Promise<Note>;
  noteActions: (template: Note, values: SlotValues) => { canCopy: boolean; canShare: boolean };
  markNoteSent: (store: OwnerStore, id: string) => Promise<void>;
  isNoteSent: (store: OwnerStore, id: string) => Promise<boolean>;
}>('../../src/logic/payrollNote.ts');

async function loadNote() {
  const load = modules['../../src/logic/payrollNote.ts'];
  expect(load, 'S10 note handling is missing').toBeTypeOf('function');
  return load!();
}

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

it('refuses a digit in model wording and shows the built in note', async () => {
  const { writeNote } = await loadNote();
  core = await boot('&device=available&cloud=0');
  const base = builtinNote();
  core.app.demo!.scripts.push({ match: '{{PERIOD}}', steps: [{ text: JSON.stringify({ ...base, body: '9 ' + base.body }) }] });
  expect(await writeNote('short')).toEqual(base);
  expect(core.app.demo!.calls).toHaveLength(1);
});

it('blocks Copy and Share while one slot is empty', async () => {
  const { noteActions } = await loadNote();
  const values = { NAME: 'Worker', EMPLOYER: 'Payroll', PERIOD: 'Nov 2 to Nov 15', HOURS_LOGGED: '35.5 h',
    HOURS_PAID: '32 h', GAP_HOURS: '3.5 h', GAP_MONEY: '$52.50' };
  expect(noteActions(builtinNote(), { ...values, NAME: '' })).toMatchObject({ canCopy: false, canShare: false });
  expect(noteActions(builtinNote(), values)).toMatchObject({ canCopy: true, canShare: true });
  // An employer is not needed: the note is written without one.
  expect(noteActions(builtinNote(), { ...values, EMPLOYER: '' })).toMatchObject({ canCopy: true, canShare: true });
});

it('saves Mark as sent for the correct stub across a read from disk', async () => {
  const { markNoteSent, isNoteSent } = await loadNote();
  const store = createMemoryOwnerStore('accounts/payroll');
  expect(await isNoteSent(store, 'stub-a')).toBe(false);
  await markNoteSent(store, 'stub-a');
  expect(await isNoteSent(store, 'stub-a')).toBe(true);
  expect(await isNoteSent(store, 'stub-b')).toBe(false);
});
