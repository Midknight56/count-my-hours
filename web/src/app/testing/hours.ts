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
