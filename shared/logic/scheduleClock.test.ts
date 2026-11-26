import { expect, test } from 'vitest';
import { checkSchedule } from './scheduleCheck';

test('an answer copied from the old placeholder shape yields no rows', () => {
  expect(checkSchedule({ days: [{ day: '<day as written>', start: 'HH:MM', end: 'HH:MM' }] }, true)).toEqual([]);
});
