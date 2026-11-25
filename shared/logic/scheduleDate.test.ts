import { describe, expect, it } from 'vitest';
import { scheduleDate } from './dayRef';
import { checkSchedule } from './scheduleCheck';
import shared from '../fixtures/logic/schedule_dates.json';

describe('a schedule column becomes a date', () => {
  it.each(shared.cases)('$name', ({ day, today, date }) => {
    expect(scheduleDate(day, today) ?? '').toBe(date);
  });

  it('dates both days of the real schedule', () => {
    const { answer, today, dates } = shared.table;
    expect(checkSchedule(answer).map((row) => scheduleDate(row.day, today))).toEqual(dates);
  });
});
