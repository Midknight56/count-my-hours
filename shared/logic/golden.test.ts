import { describe, expect, it } from 'vitest';
import { shiftMinutes } from './time';
import { periodFor, type PeriodKind } from './periods';
import { payTotals, type OvertimeRule } from './overtime';
import { checkGap, roundedPay, roundingLine } from './gap';
import { resolveDayRef } from './dayRef';
import { checkNote, fillNote } from './slots';
import { addShift, editShift, strikeShift, buildCsv, type Shift } from './record';
import type { RoundingMinutes } from './time';
import cases from '../fixtures/logic/pay.json';
import record from '../fixtures/logic/record.json';
import noteFillCases from '../fixtures/logic/note_fill_cases.json';

describe('shift length', () => {
  it.each(cases.time)('$name', ({ shift, minutes }) => {
    expect(shiftMinutes(shift)).toBe(minutes);
  });
});

describe('pay periods', () => {
  it.each(cases.periods)('$name', ({ date, kind, anchor, period }) => {
    expect(periodFor(date, kind as PeriodKind, anchor)).toEqual(period);
  });
});

function work(date: string, start: string, end: string) {
  return { start: `${date}T${start}:00-05:00`, end: `${date}T${end}:00-05:00`, unpaid_break_min: 0 };
}

describe('overtime and gross', () => {
  it.each(cases.overtime)('$name', ({ rule, shifts, rate_cents, totals }) => {
    const result = payTotals(shifts.map(({ date, start, end }) => work(date, start, end)), 1, rule as OvertimeRule, rate_cents);
    expect(result).toMatchObject(totals);
  });

  it('splits one shift at the start of the work week', () => {
    const result = payTotals([cases.week_split.shift], 1, { kind: 'none' }, 1500);
    expect(result.weeks).toEqual(cases.week_split.weeks);
  });

  it('uses the offset at the real local midnight on a clock change night', () => {
    const result = payTotals([cases.clock_week_split.shift], 0, { kind: 'none' }, 1500, 'America/New_York');
    expect(result.weeks).toEqual(cases.clock_week_split.weeks);
  });
});

describe('gap', () => {
  it.each(cases.gap)('$name', ({ logged, expected, paid, overtime, gross, verdict }) => {
    expect(checkGap(logged, expected, { regular_minutes: paid, overtime_minutes: overtime, gross_cents: gross }, 1500, 'USD'))
      .toMatchObject(verdict);
  });

  it('rounds starts and ends before repeating the same math', () => {
    const { shifts, rounding_min, exact, rounded } = cases.rounding;
    const inputs = shifts.map(({ date, start, end }) => work(date, start, end));
    expect(payTotals(inputs, 1, { kind: 'none' }, 1500)).toMatchObject(exact);
    const totals = roundedPay(inputs, 1, { kind: 'none' }, 1500, rounding_min as RoundingMinutes);
    expect(totals).toMatchObject(rounded);
    expect(roundingLine(totals, 15, 'USD')).toBe('With 15 min rounding: 8 h, $120.00.');
  });

  it('counts a short shift that rounds to the same time as zero rounded minutes', () => {
    expect(roundedPay([work('2026-03-02', '09:02', '09:04')], 1, { kind: 'none' }, 1500, 15))
      .toMatchObject({ logged_minutes: 0, expected_gross_cents: 0 });
  });

  it('uses time before the pay period to find the weekly overtime point', () => {
    const shifts = [work('2026-03-02', '08:00', '16:00'), work('2026-03-03', '08:00', '16:30')];
    expect(payTotals(shifts, 1, { kind: 'weekly', threshold_hours: 8, multiplier: 1.5 }, 1500, undefined,
      { start: '2026-03-03', end: '2026-03-16' })).toMatchObject({
      logged_minutes: 510, regular_minutes: 0, overtime_minutes: 510, expected_gross_cents: 19125,
    });
  });
});

describe('day and note', () => {
  it.each(cases.days)('$name', ({ ref, today, date }) => {
    expect(resolveDayRef(ref, today)).toBe(date);
  });

  it('refuses a digit in the proposed payroll note', () => {
    expect(checkNote(cases.note.digits)).toBe(false);
  });

  it.each(noteFillCases.cases)('$name', ({ template, values, filled }) => {
    expect(checkNote(template)).toBe(true);
    expect(fillNote(template, values)).toEqual(filled);
  });

  it('fills slots on the device and blocks export when one is empty', () => {
    const { template, values, filled } = cases.note;
    expect(checkNote(template)).toBe(true);
    expect(fillNote(template, { ...values, GAP_MONEY: '' })).toBeNull();
    expect(fillNote(template, values)).toEqual(filled);
  });
});

it('sets the entry time once and exports it with the appended edit and delete history', () => {
  const first = addShift(record.shift as Omit<Shift, 'entered_at'>, record.entered_at);
  const edited = editShift(first, { note: record.edit.note, entered_at: record.edit.at }, record.edit.at, ['edit']);
  const deleted = strikeShift(edited, record.strike_at, 'delete');
  expect(first.revisions).toEqual([]);
  expect(edited.shift.entered_at).toBe(record.entered_at);
  expect(deleted.shift.entered_at).toBe(record.entered_at);
  expect(deleted.shift.struck).toBe(true);
  expect(deleted.revisions).toEqual(record.revisions);
  expect(buildCsv([deleted])).toBe(record.csv.join('\r\n') + '\r\n');
});
