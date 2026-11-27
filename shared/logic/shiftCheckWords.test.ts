import { describe, expect, it } from 'vitest';
import { checkShiftLine } from './shiftCheck';

it('a local shift can start when another ends, but cannot overlap it', () => {
  const first = { day_ref: 'today', start: '09:00', end: '12:00', break_min: 0, quotes: { start: '9am', end: '12pm' } };
  const second = { ...first, start: '12:00', end: '17:00', quotes: { start: '12pm', end: '5pm' } };
  const line = '9am to 12pm then 12pm to 5pm';
  expect(checkShiftLine(line, { shifts: [first, second] }, '2026-11-24', '-05:00', true)).toHaveLength(2);
  const overlaps = { shifts: [first, { ...second, start: '11:00', quotes: { ...second.quotes, start: '11am' } }] };
  const corrected = '9am to 12pm then 11am to 5pm';
  expect(checkShiftLine(corrected, overlaps, '2026-11-24', '-05:00', true)).toBeNull();
  expect(checkShiftLine(corrected, overlaps, '2026-11-24', '-05:00')).toHaveLength(2);
});

// A model answer for a line written in words is accepted when its times and break are provable from the user's own
// words. On a Pixel the cloud read of such a line was rejected by this check twice: it only knew digits. A wrong time is
// still refused. The Android check has the same cases (ShiftLineWordsTest).
const check = (line: string, day_ref: string, start: string, end: string, break_min: number, from: string, to: string, why?: string) =>
  checkShiftLine(line, { shifts: [{ day_ref, start, end, break_min, quotes: { start: from, end: to, ...(why ? { break_min: why } : {}) } }] }, '2026-11-24', '-05:00');
const only = (rows: ReturnType<typeof check>) => {
  expect(rows).toHaveLength(1);
  const row = rows![0]!;
  return `${row.start.slice(11, 16)}-${row.end.slice(11, 16)}/${row.unpaid_break_min}`;
};

describe('shift lines written in words', () => {
  it('reads the line from the Pixel walk', () => {
    const line = 'Tuesday I worked from eight in the morning until quarter to five in the afternoon, forty five minute lunch';
    expect(only(check(line, 'Tuesday', '08:00', '16:45', 45, 'eight in the morning', 'quarter to five in the afternoon', 'forty five minute lunch'))).toBe('08:00-16:45/45');
  });

  it('reads times in words', () => {
    expect(only(check('Today half past eight to five', 'today', '08:30', '17:00', 0, 'half past eight', 'five'))).toBe('08:30-17:00/0');
    expect(only(check('Today quarter past seven to three in the afternoon', 'today', '07:15', '15:00', 0, 'quarter past seven', 'three in the afternoon'))).toBe('07:15-15:00/0');
    expect(only(check("Today ten o'clock to six thirty in the evening", 'today', '10:00', '18:30', 0, "ten o'clock", 'six thirty in the evening'))).toBe('10:00-18:30/0');
    expect(only(check('Today nine to five', 'today', '09:00', '17:00', 0, 'nine', 'five'))).toBe('09:00-17:00/0');
  });

  it('reads breaks in words', () => {
    expect(only(check('Today 9 to 5, twenty minute break', 'today', '09:00', '17:00', 20, '9', '5', 'twenty minute break'))).toBe('09:00-17:00/20');
    expect(only(check('Today 9 to 5, forty-five minutes off', 'today', '09:00', '17:00', 45, '9', '5', 'forty-five minutes off'))).toBe('09:00-17:00/45');
  });

  it('still refuses a wrong time or break', () => {
    expect(check('Today eight in the morning to five', 'today', '09:00', '17:00', 0, 'eight in the morning', 'five')).toBeNull();
    expect(check('Today nine to quarter to five', 'today', '09:00', '17:45', 0, 'nine', 'quarter to five')).toBeNull();
    expect(check('Today nine to five, twenty minute break', 'today', '09:00', '17:00', 30, 'nine', 'five', 'twenty minute break')).toBeNull();
    expect(check('Today worked a long day', 'today', '08:00', '17:00', 0, 'eight', 'five')).toBeNull();
  });

  it('does not read an evening time as a morning time', () => {
    expect(check('Today eight in the evening to ten', 'today', '08:00', '10:00', 0, 'eight in the evening', 'ten')).toBeNull();
    expect(check('Today eight in the evening to ten', 'today', '08:00', '10:00', 0, 'eight', 'ten')).toBeNull();
  });
});
