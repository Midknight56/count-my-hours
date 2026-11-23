import { expect, it } from 'vitest';
import { getDocument } from 'pdfjs-dist/legacy/build/pdf.mjs';
import fixture from '@shared/fixtures/logic/record.json';
import { withWorkspaceFields } from '@shared/fixtures/workspace-fields';
import type { ShiftRecord } from '@shared/logic/record';
import { changes } from '../../src/data/journal';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo } from '../../src/data/repo';
import { schemaGuard } from '../../src/data/schemas';
import localRecords from '@shared/fixtures/local/records.json';

const modules = import.meta.glob<{
  exportCsv: (records: ShiftRecord[]) => string;
  exportPdf: (records: ShiftRecord[]) => Promise<Uint8Array>;
}>('../../src/logic/export.ts');
const dataModules = import.meta.glob<typeof import('../../src/data/hours')>('../../src/data/hours.ts');

function recordFixture(): ShiftRecord {
  return {
    shift: { ...fixture.shift, source: 'typed', entered_at: fixture.entered_at, note: fixture.edit.note, struck: true },
    revisions: [
      { ...fixture.revisions[0]!, field: 'note', old: '', new: fixture.edit.note },
      { ...fixture.revisions[1]!, field: 'struck', old: false, new: true },
    ],
  };
}

it('keeps entered_at across edits and strikes and journals both revisions', async () => {
  const store = createMemoryOwnerStore('accounts/record');
  let time = new Date(fixture.entered_at).toISOString();
  const repo = createRepo({ store, now: () => time });
  await repo.createWorkspace(withWorkspaceFields({ name: 'My job' }));
  const load = dataModules['../../src/data/hours.ts'];
  expect(load, 'shift repository is missing').toBeTypeOf('function');
  const { createHours } = await load!();
  let hours = createHours(repo, store, () => time);
  time = fixture.entered_at;
  const { id: _fixtureId, ...input } = recordFixture().shift;
  const { entered_at: _initialStamp, ...fields } = input;
  const added = (await hours.addShift({ ...fields, note: '', struck: false }))!;
  time = fixture.edit.at;
  await hours.editShift(added.id, { note: 'Added a note', entered_at: time });
  time = fixture.strike_at;
  await hours.strikeShift(added.id);
  await repo.load();
  hours = createHours(repo, store, () => time);
  const [record] = (await hours.read()).records;
  expect(record!.shift).toMatchObject({ id: added.id, entered_at: fixture.entered_at, struck: true });
  expect(record!.revisions).toEqual([
    expect.objectContaining({ field: 'note', new: 'Added a note', at: fixture.edit.at }),
    expect.objectContaining({ field: 'struck', old: false, new: true, at: fixture.strike_at }),
  ]);
  expect((await changes(store)).filter(({ value }) => value.path.includes('/revisions/'))).toHaveLength(2);
});

it.each(['shifts', 'stubs', 'cards', 'revisions'])('accepts a journal path for %s', (collection) => {
  const id = '00000000-0000-4000-8000-000000000015';
  const parent = collection === 'revisions' ? [localRecords.change.path, 'shifts', id] : [localRecords.change.path];
  const path = [...parent, collection, id].join('/');
  const change = { ...localRecords.change, path };
  expect(schemaGuard.check('local/change.schema.json', change)).toMatchObject({ ok: true });
});

it('prints the original entry time and struck rows in the CSV and PDF', async () => {
  const load = modules['../../src/logic/export.ts'];
  expect(load, 'record exports are missing').toBeTypeOf('function');
  const { exportCsv, exportPdf } = await load!();
  const records = [recordFixture()];
  expect(exportCsv(records)).toBe(fixture.csv.join('\r\n') + '\r\n');
  const pdf = await exportPdf(records);
  const task = getDocument({ data: pdf, useSystemFonts: true });
  let printed = '';
  try {
    const document = await task.promise;
    for (let number = 1; number <= document.numPages; number++) {
      const page = await document.getPage(number);
      const content = await page.getTextContent();
      printed += content.items.flatMap((item) => 'str' in item ? [item.str + (item.hasEOL ? '\n' : '')] : []).join('') + '\n';
    }
  } finally {
    await task.destroy();
  }
  expect(printed).toContain(fixture.entered_at);
  expect(printed).toMatch(/Struck[^\S\r\n]+Yes|Struck[^\r\n]*No[^\r\n]*Yes/);
  expect(printed).toContain(fixture.edit.note);
});
