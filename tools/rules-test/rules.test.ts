import { readFileSync } from 'node:fs';
import { afterAll, beforeAll, beforeEach, expect, it } from 'vitest';
import { assertFails, assertSucceeds, initializeTestEnvironment, type RulesTestEnvironment } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDocFromServer, getDocsFromServer, serverTimestamp, setDoc, updateDoc, writeBatch, type Firestore } from 'firebase/firestore';
import { withWorkspaceFields } from '../../shared/fixtures/workspace-fields';
import deviceOnly from '../../shared/tables/device_only.json';

const id = '00000000-0000-4000-8000-000000000001';
const path = 'users/alice/workspaces/' + id;
const marker = 'users/alice/deletion/marker';
const at = '2026-11-17T12:00:00.000Z';
const later = '2026-11-17T12:05:00.000Z';
const mark = () => ({ schema_version: 1, started_at: serverTimestamp() });
const verdict = { logged_hours: 8, paid_hours: null, gap_hours: null, expected_gross: 120, gap_money: null, state: 'cannot_tell' };
const records = {
  workspace: {
    path, data: withWorkspaceFields({ id, schema_version: 1, name: 'Example', revision: 1, created_at: at, updated_at: at }),
    edit: { revision: 2, name: 'Renamed' },
  },
  shift: {
    path: path + '/shifts/shift-1',
    data: { id: 'shift-1', date: '2026-11-17', start: '2026-11-17T08:30:00-05:00', end: '2026-11-17T16:30:00-05:00',
      unpaid_break_min: 0, source: 'typed', entered_at: at, planned: false, note: '', struck: false },
    edit: { struck: true },
  },
  stub: {
    path: path + '/stubs/stub-1',
    data: { id: 'stub-1', period_start: null, period_end: null, regular_hours: 8.5, overtime_hours: null, rate: 15,
      gross: null, quotes: { regular_hours: '8.5' }, side: 'typed', at, verdict },
    edit: { period_start: '2026-11-01', regular_hours: 400 },
  },
  card: {
    path: path + '/cards/card-1',
    data: { id: 'card-1', topic: 'breaks', quote: 'Example quote', source_name: 'Example source' },
    edit: { topic: 'other' },
  },
  revision: {
    path: path + '/shifts/shift-1/revisions/revision-1',
    data: { id: 'revision-1', target: 'shift-1', field: 'struck', old: false, new: true, at },
    edit: { new: false },
  },
  job: {
    path: path + '/jobs/' + id,
    data: { id, schema_version: 1, kind: 'task', state: 'queued', device_id: id, payload_ref: 'work/' + id,
      payload_bytes: 0, attempts: 0, model_index: 0, next_try_at: null, last_error: null, created_at: at, updated_at: at },
    edit: { state: 'running' },
  },
};
type Kind = keyof typeof records;

const rulesFile = process.env.RULES_FILE ?? new URL('../../firebase/firestore.rules', import.meta.url);
const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8081').split(':');
let env: RulesTestEnvironment;

const database = (uid?: string) =>
  (uid ? env.authenticatedContext(uid) : env.unauthenticatedContext()).firestore() as unknown as Firestore;
const owner = (kind: Kind) => doc(database('alice'), records[kind].path);

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-count-my-hours',
    firestore: { rules: readFileSync(rulesFile, 'utf8'), host, port: Number(port) },
  });
});
afterAll(async () => { await env?.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); });

async function seed(kind: Kind, existing: boolean) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore() as unknown as Firestore;
    if (kind !== 'workspace') await setDoc(doc(db, path), records.workspace.data);
    if (existing) await setDoc(doc(db, records[kind].path), records[kind].data);
  });
}

// Run every check in a group, even when a request unexpectedly succeeds.
async function refuseAll(...requests: Array<() => Promise<unknown>>) {
  const failures: unknown[] = [];
  for (const request of requests) {
    try {
      await assertFails(request());
    } catch (error) {
      failures.push(error);
    }
  }
  if (failures.length === 0) return;
  if (failures.length === requests.length && failures.every(
    (error) => error instanceof Error && error.message === 'Expected request to fail, but it succeeded.',
  )) throw new Error('All refusal requests succeeded');
  throw new AggregateError(failures, 'Refusal group failed');
}

for (const kind of Object.keys(records) as Kind[]) {
  const record = records[kind];
  it('allows the owner to create and read ' + kind, async () => {
    await seed(kind, false);
    const ref = owner(kind);
    await assertSucceeds(setDoc(ref, record.data));
    expect((await getDocFromServer(ref)).data()).toEqual(record.data);
    expect((await getDocsFromServer(ref.parent)).docs.map((item) => item.id)).toEqual([ref.id]);
  });

  if (kind !== 'revision') {
    it('allows the owner to update ' + kind, async () => {
      await seed(kind, true);
      const ref = owner(kind);
      await assertSucceeds(updateDoc(ref, record.edit));
      expect((await getDocFromServer(ref)).data()).toEqual({ ...record.data, ...record.edit });
    });
  }

  for (const [actor, uid] of [['stranger', 'bob'], ['signed-out user', undefined]] as const) {
    it('refuses ' + actor + ' access to ' + kind, async () => {
      await seed(kind, true);
      const ref = doc(database(uid), record.path);
      await refuseAll(
        () => getDocFromServer(ref),
        () => getDocsFromServer(ref.parent),
        () => updateDoc(ref, record.edit),
        () => deleteDoc(ref),
        async () => {
          await env.withSecurityRulesDisabled(async (ctx) => {
            await deleteDoc(doc(ctx.firestore() as unknown as Firestore, record.path));
          });
          await setDoc(ref, record.data);
        },
      );
    });
  }

  it('refuses a mismatched ' + kind + ' ID on create', async () => {
    await seed(kind, false);
    await refuseAll(() => setDoc(owner(kind), { ...record.data, id: '00000000-0000-4000-8000-000000000099' }));
  });

  it('refuses ' + kind + ' writes after the marker', async () => {
    await seed(kind, true);
    const db = database('alice');
    const ref = doc(db, record.path);
    await setDoc(doc(db, marker), mark());
    await refuseAll(() => updateDoc(ref, record.edit));
  });

  it('refuses ' + kind + ' recreation after owner deletion', async () => {
    await seed(kind, true);
    const db = database('alice');
    const ref = doc(db, record.path);
    await setDoc(doc(db, marker), mark());
    await assertSucceeds(deleteDoc(ref));
    await refuseAll(() => setDoc(ref, record.data));
  });
}

for (const [kind, field, value] of [
  ['workspace', 'week_start', 7],
  ['workspace', 'rounding_min', 10],
  ['workspace', 'rate', -1],
  ['workspace', 'ot_rule', { kind: 'weekly', threshold_hours: 40 }],
  ['workspace', 'period_anchor', '2026-02-29'],
  ['shift', 'unpaid_break_min', -1],
  ['shift', 'start', '2026-11-17T08:30:01-05:00'],
  ['stub', 'regular_hours', 401],
  ['stub', 'overtime_hours', 401],
  ['stub', 'quotes', { regular_hours: 8 }],
  ['stub', 'verdict', { ...verdict, summary: 'Free text' }],
  ['stub', 'verdict', { ...verdict, state: 'unknown' }],
  ['card', 'topic', 'unknown'],
  ['revision', 'field', 'entered_at'],
  ['revision', 'new', { struck: true }],
  ['job', 'state', 'unknown'],
] as const) {
  it('refuses invalid ' + kind + '.' + field + ' = ' + JSON.stringify(value), async () => {
    await seed(kind, false);
    await refuseAll(() => setDoc(owner(kind), { ...records[kind].data, [field]: value }));
  });
}

for (const kind of ['shift', 'stub'] as const) {
  it('refuses every device-only field on ' + kind, async () => {
    await seed(kind, false);
    await refuseAll(...deviceOnly.map((key) => () => setDoc(owner(kind), { ...records[kind].data, [key]: 'private' })));
  });
}

it('refuses a workspace missing its pay fields', async () => {
  const { id, schema_version, name, revision, created_at, updated_at } = records.workspace.data;
  await refuseAll(() => setDoc(owner('workspace'), { id, schema_version, name, revision, created_at, updated_at }));
});

it('refuses infinite and NaN workspace rates', async () => {
  const ref = owner('workspace');
  const data = records.workspace.data;
  await refuseAll(
    () => setDoc(ref, { ...data, rate: Infinity }),
    () => setDoc(ref, { ...data, rate: NaN }),
  );
});

it('refuses an extra workspace field and short or long names', async () => {
  const ref = owner('workspace');
  const data = records.workspace.data;
  await refuseAll(
    () => setDoc(ref, { ...data, extra: true }),
    () => setDoc(ref, { ...data, name: '' }),
    () => setDoc(ref, { ...data, name: 'a'.repeat(61) }),
  );
});

it('refuses stale or skipped workspace revisions and a changed creation time', async () => {
  await seed('workspace', true);
  const ref = owner('workspace');
  await refuseAll(
    () => updateDoc(ref, { revision: 1 }),
    () => updateDoc(ref, { revision: 3 }),
    () => updateDoc(ref, { revision: 2, created_at: later }),
  );
});

it('refuses a changed shift entered_at', async () => {
  await seed('shift', true);
  await refuseAll(() => updateDoc(owner('shift'), { entered_at: later }));
});

it('refuses a revision update', async () => {
  await seed('revision', true);
  await refuseAll(() => updateDoc(owner('revision'), records.revision.edit));
});

it('allows the owner to create and read a stub revision', async () => {
  await seed('stub', false);
  await setDoc(doc(database('alice'), records.stub.path), records.stub.data);
  const revisionPath = records.stub.path + '/revisions/revision-1';
  const ref = doc(database('alice'), revisionPath);
  await assertSucceeds(setDoc(ref, records.revision.data));
  expect((await getDocFromServer(ref)).data()).toEqual(records.revision.data);
});

it('refuses a revision directly under the workspace', async () => {
  await seed('workspace', true);
  await refuseAll(() => setDoc(doc(database('alice'), path + '/revisions/revision-1'), records.revision.data));
});

it('refuses a revision update at the nested path', async () => {
  await seed('revision', true);
  await refuseAll(() => updateDoc(owner('revision'), records.revision.edit));
});

it('refuses a shift write in the same batch as the marker', async () => {
  await seed('shift', false);
  const db = database('alice');
  const batch = writeBatch(db);
  batch.set(doc(db, marker), mark());
  batch.set(doc(db, records.shift.path), records.shift.data);
  await refuseAll(() => batch.commit());
});

it('refuses an unknown subcollection and a top-level collection', async () => {
  const db = database('alice');
  await seed('workspace', true);
  await refuseAll(
    () => setDoc(doc(db, path + '/extra/example'), { enabled: true }),
    () => getDocFromServer(doc(db, 'other/example')),
  );
});

it('allows the owner to create and read the deletion marker with server time', async () => {
  const ref = doc(database('alice'), marker);
  await assertSucceeds(setDoc(ref, mark()));
  expect((await getDocFromServer(ref)).exists()).toBe(true);
});

for (const [actor, uid] of [['stranger', 'bob'], ['signed-out user', undefined]] as const) {
  it('refuses ' + actor + ' access to the deletion marker', async () => {
    const ref = doc(database(uid), marker);
    await refuseAll(() => setDoc(ref, mark()));
  });

  it('refuses ' + actor + ' reads, updates, and deletes of the deletion marker', async () => {
    await setDoc(doc(database('alice'), marker), mark());
    const ref = doc(database(uid), marker);
    await refuseAll(
      () => getDocFromServer(ref),
      () => getDocsFromServer(collection(database(uid), 'users/alice/deletion')),
      () => updateDoc(ref, mark()),
      () => deleteDoc(ref),
    );
  });
}

it('refuses a marker with client time or at the wrong ID', async () => {
  const db = database('alice');
  await refuseAll(
    () => setDoc(doc(db, marker), { ...mark(), started_at: new Date(at) }),
    () => setDoc(doc(db, 'users/alice/deletion/other'), mark()),
  );
});

it('refuses owner changes or deletes of the marker', async () => {
  const ref = doc(database('alice'), marker);
  await setDoc(ref, mark());
  await refuseAll(() => updateDoc(ref, mark()), () => deleteDoc(ref));
});
