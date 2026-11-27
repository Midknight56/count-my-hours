import { expect, it } from 'vitest';
import { checkShiftLine, type ShiftAnswer } from './shiftCheck';

const today = '2026-10-14';
const zone = 'America/Halifax';
const shift = {
  day_ref: 'today', start: '08:00', end: '16:00', break_min: 30,
  quotes: { start: '8am', end: '4pm', break_min: '30m' },
};
const check = (line: string, shifts: ShiftAnswer['shifts']) =>
  checkShiftLine(line, { shifts }, today, zone, true);

it('reads 30m in the break quote as 30 minutes', () => {
  expect(check('⏰ 8am ➡ 4pm 🍔 30m', [shift])).toEqual([{
    date: today, start: '2026-10-14T08:00:00-03:00', end: '2026-10-14T16:00:00-03:00', unpaid_break_min: 30,
  }]);
});

it('requires an attached m in a break quote that matches the proposed minutes', () => {
  expect(check('8am to 4pm, 30m', [{ ...shift, quotes: { start: '8am', end: '4pm' } }])).toBeNull();
  expect(check('8am to 4pm, 30 m', [{ ...shift, quotes: { ...shift.quotes, break_min: '30 m' } }])).toBeNull();
  expect(check('8am to 4pm, 30m', [{ ...shift, break_min: 20 }])).toBeNull();
});

it('refuses m in either time quote', () => {
  expect(check('8m to 4pm', [{ ...shift, break_min: 0, quotes: { start: '8m', end: '4pm' } }])).toBeNull();
  expect(check('8am to 4m', [{ ...shift, break_min: 0, quotes: { start: '8am', end: '4m' } }])).toBeNull();
});

it.each([['30 min', 30], ['half hour', 30], ['an hour lunch', 60]])('still reads %s as a break', (quote, minutes) => {
  expect(check(`8am to 4pm, ${quote}`, [{ ...shift, break_min: minutes, quotes: { ...shift.quotes, break_min: quote } }]))
    .toMatchObject([{ unpaid_break_min: minutes }]);
});

it('keeps the empty reply for 9-1 and 2-6', () => {
  expect(check('9-1 and 2-6', [])).toEqual([]);
});

it('still reads nine to five with no break', () => {
  expect(check('nine to five', [{
    ...shift, start: '09:00', end: '17:00', break_min: 0, quotes: { start: 'nine', end: 'five' },
  }])).toEqual([{
    date: today, start: '2026-10-14T09:00:00-03:00', end: '2026-10-14T17:00:00-03:00', unpaid_break_min: 0,
  }]);
});
