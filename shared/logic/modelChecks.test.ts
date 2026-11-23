import { describe, expect, it } from 'vitest';
import lines from '../fixtures/ai/f1_lines.json';
import stubs from '../fixtures/ai/f3_stubs.json';
import scheduleGood from '../fixtures/ai/f2_good.json';
import scheduleBad from '../fixtures/ai/f2_bad.json';
import rulesGood from '../fixtures/ai/f4_good.json';
import rulesBad from '../fixtures/ai/f4_bad.json';
import noteGood from '../fixtures/ai/f5_good.json';
import noteBad from '../fixtures/ai/f5_bad.json';
import { checkShiftLine, cloudBody as shiftCloudBody, cloudPreview } from './shiftCheck';
import { checkSchedule } from './scheduleCheck';
import { checkStub } from './stubCheck';
import { checkRules, cloudBody as rulesCloudBody, type RuleAnswer } from './ruleCheck';
import { builtinNote, checkNote, cloudBody as noteCloudBody, fillNote } from './slots';
import { addShift, buildCsv, type Shift } from './record';
import { checkGap } from './gap';
import { payTotals } from './overtime';
import { periodFor } from './periods';
import record from '../fixtures/logic/record.json';
import pay from '../fixtures/logic/pay.json';

describe('on device answers', () => {
  it.each(lines.cases)('F1 $name', ({ line, answer, today, zone, expected }) => {
    expect(checkShiftLine(line, answer, today, zone)).toEqual(expected);
  });

  it('F1 refuses quotes that drop a leading digit or change an explicit time of day', () => {
    const check = (line: string, start: string, end: string, startQuote: string, endQuote: string) =>
      checkShiftLine(line, { shifts: [{ day_ref: 'today', start, end, break_min: 0,
        quotes: { start: startQuote, end: endQuote } }] }, '2026-03-09', '-04:00');
    expect(check('19:45 to 22:00', '09:45', '22:00', '9:45', '22:00')).toBeNull();
    expect(check('9 am to 5 pm', '21:00', '17:00', '9', '5')).toBeNull();
    expect(check('9 pm to 5 am', '21:00', '05:00', '9', '5')).toHaveLength(1);
  });

  it.each([scheduleGood, scheduleBad])('F2 checks times in the proposed schedule row', ({ answer, expected }) => {
    expect(checkSchedule(answer)).toEqual(expected);
  });

  it.each(stubs.cases)('F3 $name', ({ text, answer, expected }) => {
    expect(checkStub(answer, text)).toEqual(expected);
  });
});

describe('cloud answers', () => {
  it.each([rulesGood, rulesBad])('F4 keeps exact quotes', ({ text, answer, expected }) => {
    expect(checkRules(text, answer as RuleAnswer)).toEqual(expected);
  });

  it.each([noteGood, noteBad])('F5 note accepted: $expected', ({ answer, expected }) => {
    expect(checkNote(answer)).toBe(expected);
  });

  it('refuses a digit even with all slots present and blocks unknown slots', () => {
    expect(checkNote({ ...noteGood.answer, subject: 'Hours ２ for {{PERIOD}}' })).toBe(false);
    expect(fillNote({ ...noteGood.answer, body: noteGood.answer.body + ' {{EXTRA}}' }, pay.note.values)).toBeNull();
    expect(fillNote(builtinNote(), pay.note.values)).toMatchObject({ subject: 'Hours for March 1 to 14' });
  });
});

const privateFields = {
  own_name: 'Nimble Thimble',
  employer_name: 'Moss Kettle Works',
  name_on_schedule: 'Thimble, N.',
  stub_text: 'Nimble Thimble\nA private pay slip reads 32 h.',
  schedule_text: 'Late stock shift at a private site.',
  stub_picture: 'private stub bytes',
  schedule_picture: 'private schedule bytes',
};

describe('device only data', () => {
  it('F1 sends only the exact redacted line that was approved and its date context', () => {
    const today = '2026-03-09';
    const line = 'NIMBLE THIMBLE at Moss Kettle Works (Thimble, N.) worked 9 to 5';
    const preview = cloudPreview(line, today, privateFields);
    expect(shiftCloudBody(line, today, privateFields, null)).toBeNull();
    expect(shiftCloudBody(line + ':30', today, privateFields, preview)).toBeNull();
    const body = shiftCloudBody(line, today, privateFields, preview);
    expect(body).toEqual({ line: 'at  () worked 9 to 5', date: today, weekday: 'Monday' });
    for (const value of Object.values(privateFields)) {
      expect(JSON.stringify(body).toLowerCase()).not.toContain(value.toLowerCase());
    }
    expect(cloudPreview(privateFields.stub_text + ' Worked 9 to 5', today, privateFields)).toBeNull();
    expect(cloudPreview(privateFields.schedule_text, today, privateFields)).toBeNull();
    expect(cloudPreview(privateFields.stub_picture, today, privateFields)).toBeNull();
  });

  it('F4 sends only public page text and rejects private inputs', () => {
    const body = rulesCloudBody(rulesGood.text, privateFields);
    expect(body).toEqual({ text: rulesGood.text });
    for (const value of Object.values(privateFields)) {
      expect(JSON.stringify(body)).not.toContain(value);
    }
    for (const text of Object.values(privateFields)) {
      expect(rulesCloudBody(rulesGood.text + '\n' + text, privateFields)).toBeNull();
    }
  });

  it('F5 sends the kind of gap and tone alone', () => {
    const unsafe = noteCloudBody as (kind: unknown, tone: unknown, extra: unknown) => unknown;
    expect(unsafe('short', 'polite', privateFields)).toEqual({ kind: 'short', tone: 'polite' });
    expect(unsafe(privateFields.stub_text, 'polite', privateFields)).toBeNull();
    expect(unsafe('short', privateFields.own_name, privateFields)).toBeNull();
  });

  it('constructs a stored shift from its allowed fields', () => {
    const input = { ...record.shift, ...privateFields, source: 'typed' as const };
    const result = addShift(input, record.entered_at);
    for (const key of Object.keys(privateFields)) expect(result.shift).not.toHaveProperty(key);
  });
});

it('checks two weeks of typed shifts, fills a note, and exports the dated log', () => {
  const rows = [
    ['2026-03-02', '17:00'], ['2026-03-04', '17:00'], ['2026-03-06', '17:00'],
    ['2026-03-10', '17:00'], ['2026-03-13', '12:30'],
  ];
  const saved = rows.map(([date, end], index) => {
    const line = `${date} 09:00 to ${end}`;
    const answer = { shifts: [{ day_ref: date, start: '09:00', end, break_min: 0, quotes: { start: '09:00', end } }] };
    const proposed = checkShiftLine(line, answer, date, 'America/New_York');
    expect(proposed).toHaveLength(1);
    const input = { ...proposed![0], id: `shift-${index}`, source: 'typed', note: '', planned: false, struck: false } satisfies Omit<Shift, 'entered_at'>;
    return addShift(input, `${date}T21:00:00Z`);
  });
  const stub = checkStub(stubs.cases[0].answer, stubs.cases[0].text);
  const period = periodFor('2026-03-13', 'biweekly', '2026-03-01');
  expect(period).toEqual({ start: stub.period_start?.value, end: stub.period_end?.value });
  const totals = payTotals(saved.map(({ shift }) => shift), 1, { kind: 'weekly', threshold_hours: 40, multiplier: 1.5 }, 1500,
    'America/New_York', period);
  const verdict = checkGap(totals.logged_minutes, totals.expected_gross_cents, {
    regular_minutes: stub.regular_minutes?.value ?? null,
    overtime_minutes: stub.overtime_minutes?.value ?? null,
    gross_cents: stub.gross_cents?.value ?? null,
  }, 1500, 'USD');
  expect(verdict.line).toBe('Paid 32 h. You logged 35.5 h. $52.50 short.');
  expect(fillNote(builtinNote(), pay.note.values)?.body).toContain('$52.50');
  const csv = buildCsv(saved);
  for (const { shift } of saved) expect(csv).toContain(shift.entered_at);
});
