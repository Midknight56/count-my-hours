import { expect, test } from 'vitest';
import { checkSchedule } from './scheduleCheck';

test('a later span can start when an earlier span ends', () => {
  const days = [{ day: 'Monday', start: '08:00', end: '12:00' }, { day: 'Monday', start: '12:00', end: '16:00' }];
  expect(checkSchedule({ days }, true)).toEqual(days);
});

test('a reversed local span blanks all rows with the same day label, even if separated by other rows', () => {
  const days = [{ day: 'Mon 10/19', start: '08:00', end: '12:00' }, { day: 'Tue 10/20', start: '08:00', end: '12:00' },
    { day: ' MON  10/19 ', start: '01:00', end: '05:00' }];
  expect(checkSchedule({ days }, true)).toEqual([
    { day: days[0].day, start: '', end: '' }, days[1], { day: days[2].day, start: '', end: '' },
  ]);
  expect(checkSchedule({ days })).toEqual(days);
});

test('an answer copied from the old placeholder shape yields no rows', () => {
  expect(checkSchedule({ days: [{ day: '<day as written>', start: 'HH:MM', end: 'HH:MM' }] }, true)).toEqual([]);
});
