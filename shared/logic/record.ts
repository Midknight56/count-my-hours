import strings from '../tables/strings.domain.en.json';
import { dateMillis } from './dayRef';
import { shiftMinutes } from './time';

export interface Shift {
  id: string;
  date: string;
  start: string;
  end: string;
  unpaid_break_min: number;
  source: 'typed' | 'picker' | 'schedule';
  entered_at: string;
  planned: boolean;
  note: string;
  struck: boolean;
}

const editable = ['date', 'start', 'end', 'unpaid_break_min', 'planned', 'note'] as const;
type Editable = Pick<Shift, typeof editable[number]>;
type RevisionField = keyof Editable | 'struck';

export interface Revision {
  id: string;
  target: string;
  field: RevisionField;
  old: Shift[RevisionField];
  new: Shift[RevisionField];
  at: string;
}

export interface ShiftRecord { shift: Shift; revisions: readonly Revision[] }

function validate(shift: Shift): void {
  if (dateMillis(shift.date) === null || shift.date !== shift.start.slice(0, 10) || shiftMinutes(shift) === null) {
    throw new RangeError('Invalid shift');
  }
}

export function addShift(input: Omit<Shift, 'entered_at'>, enteredAt: string): ShiftRecord {
  const { id, date, start, end, unpaid_break_min, source, planned, note, struck } = input;
  const shift = { id, date, start, end, unpaid_break_min, source, planned, note, struck, entered_at: enteredAt };
  validate(shift);
  return { shift, revisions: [] };
}

export function editShift(
  record: ShiftRecord, patch: Partial<Shift>, at: string, revisionIds: readonly string[],
): ShiftRecord {
  const shift = { ...record.shift };
  const changed = editable.filter((field) => patch[field] !== undefined && patch[field] !== shift[field]);
  const ids = new Set(record.revisions.map((revision) => revision.id));
  const edits = changed.map((field, i) => {
    const id = revisionIds[i];
    if (!id || ids.has(id)) throw new RangeError('A new revision ID is required');
    ids.add(id);
    const old = shift[field];
    const value = patch[field]!;
    Object.assign(shift, { [field]: value });
    return { id, target: shift.id, field, old, new: value, at };
  });
  validate(shift);
  return { shift, revisions: [...record.revisions, ...edits] };
}

export function strikeShift(record: ShiftRecord, at: string, id: string): ShiftRecord {
  if (record.shift.struck) return record;
  if (!id || record.revisions.some((revision) => revision.id === id)) throw new RangeError('A new revision ID is required');
  return {
    shift: { ...record.shift, struck: true },
    revisions: [...record.revisions, { id, target: record.shift.id, field: 'struck', old: false, new: true, at }],
  };
}

function cell(value: string | number | boolean): string {
  const text = typeof value === 'boolean' ? (value ? strings['s11.yes'] : strings['s11.no']) : String(value);
  const safe = /^[\s]*[=+\-@]|^[\t\r\n]/.test(text) ? "'" + text : text;
  return '"' + safe.replace(/"/g, '""') + '"';
}

const columns = [
  strings['s11.col_id'], strings['s11.col_date'], strings['s11.col_start'], strings['s11.col_end'],
  strings['s11.col_break'], strings['s11.col_source'], strings['s11.col_entered'], strings['s11.col_planned'],
  strings['s11.col_note'], strings['s11.col_struck'], strings['s11.col_field'], strings['s11.col_old'],
  strings['s11.col_new'], strings['s11.col_changed'],
];
const sourceLabels = { typed: strings['s11.source_typed'], picker: strings['s11.source_picker'], schedule: strings['s11.source_schedule'] };
const fieldLabels = {
  date: strings['s11.col_date'], start: strings['s11.col_start'], end: strings['s11.col_end'],
  unpaid_break_min: strings['s11.col_break'], planned: strings['s11.col_planned'],
  note: strings['s11.col_note'], struck: strings['s11.col_struck'],
};

export function buildCsv(records: readonly ShiftRecord[]): string {
  const rows: Array<Array<string | number | boolean>> = [columns];
  for (const { shift, revisions } of records) {
    rows.push([shift.id, shift.date, shift.start, shift.end, shift.unpaid_break_min, sourceLabels[shift.source],
      shift.entered_at, shift.planned, shift.note, shift.struck, '', '', '', '']);
    for (const revision of revisions) {
      rows.push([revision.target, '', '', '', '', '', '', '', '', '', fieldLabels[revision.field],
        revision.old, revision.new, revision.at]);
    }
  }
  return rows.map((row) => row.map(cell).join(',')).join('\r\n') + '\r\n';
}
