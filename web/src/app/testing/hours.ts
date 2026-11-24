import fixture from '@shared/fixtures/logic/record.json';
import type { HoursWorkspace } from '../../data/hours';
import type { OwnerStore } from '../../data/ownerStore';
import { workspacePath, type Repo } from '../../data/repo';
import { addShift } from '@shared/logic/record';
import { savedVerdict, stubVerdict } from '../../logic/verdict';

export async function sampleHours(repo: Repo, store: OwnerStore) {
  const workspace = repo.snap().workspace as HoursWorkspace;
  const root = workspacePath(workspace.id);
  const { shift } = addShift({ ...fixture.shift, source: 'typed' }, fixture.entered_at);
  const fields = {
    period_start: shift.date, period_end: shift.date, regular_hours: 4, overtime_hours: 0, rate: null, gross: null,
  };
  const stub = {
    ...fields, id: crypto.randomUUID(), at: fixture.entered_at, side: 'typed', quotes: {},
    verdict: savedVerdict(stubVerdict(workspace, [shift], fields)),
  };
  await store.tx(['records', 'meta'], (tx) => {
    tx.put('records', root, { ...workspace, own_name: workspace.name, employer_name: workspace.name });
    tx.put('records', root + '/shifts/' + shift.id, shift);
    tx.put('records', root + '/stubs/' + stub.id, stub);
    tx.put('meta', 'hours-fixture', true);
  });
  await repo.load();
}

/**
 * The 24 Nov 2026 design board's story, for the pictures (test builds only, ?seed=punch): the week of Nov 2 (18 h) and the
 * week of Nov 9 (17.5 h), a stub for Nov 2 to Nov 15 that paid 32 h, so 3.5 h and $52.50 short. Week starts Monday.
 */
export async function samplePunch(repo: Repo, store: OwnerStore) {
  const base = repo.snap().workspace as HoursWorkspace;
  const workspace = { ...base, week_start: 1, currency: 'USD', own_name: 'Alex', employer_name: 'Pier Cafe' };
  const root = workspacePath(workspace.id);
  const entered = '2026-11-09T19:00:00-05:00';
  const make = (id: string, date: string, from: string, to: string) =>
    addShift({ id, date, start: `${date}T${from}:00-05:00`, end: `${date}T${to}:00-05:00`, unpaid_break_min: 0, source: 'typed', planned: false, note: '', struck: false }, entered).shift;
  const shifts = [make('s-nov2', '2026-11-02', '09:00', '18:00'), make('s-nov3', '2026-11-03', '09:00', '18:00'),
    make('s-nov9', '2026-11-09', '09:00', '18:00'), make('s-nov10', '2026-11-10', '09:00', '17:30')];
  const fields = { period_start: '2026-11-02', period_end: '2026-11-15', regular_hours: 32, overtime_hours: 0, rate: 15, gross: 480 };
  const stub = { ...fields, id: 'stub-nov2', at: entered, side: 'typed', quotes: {}, verdict: savedVerdict(stubVerdict(workspace, shifts, fields)) };
  await store.tx(['records', 'meta'], (tx) => {
    tx.put('records', root, { ...workspace, own_name: 'Alex', employer_name: 'Pier Cafe' });
    for (const shift of shifts) tx.put('records', root + '/shifts/' + shift.id, shift);
    tx.put('records', root + '/stubs/' + stub.id, stub);
    tx.put('meta', 'hours-fixture', true);
  });
  await repo.load();
}
