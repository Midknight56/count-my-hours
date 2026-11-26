import { describe, expect, it } from 'vitest';
import { checkShiftLine, type ShiftAnswer } from './shiftCheck';
import shared from '../fixtures/logic/line_date_cases.json';

describe('the date a typed shift line names', () => {
  it.each(shared.cases)('$name', ({ line, today, answer, dates }) => {
    const read = checkShiftLine(line, answer as ShiftAnswer, today, 'America/Halifax');
    expect(read?.map((shift) => shift.date) ?? null).toEqual(dates);
  });
});
