import { expect, test } from 'vitest';
import { checkSchedule } from './scheduleCheck';
import fixtures from '../fixtures/logic/schedule_clock.json';
import proposals from '../fixtures/logic/schedule_proposals.json';

test.each(fixtures.cases)('$name', ({ answer, expected }) => {
  expect(checkSchedule(answer, true)).toEqual(expected);
});

test.each(proposals.cases)('$name', ({ answer, expected }) => {
  expect(checkSchedule(answer, true)).toEqual(expected);
});

test('an answer copied from the old placeholder shape yields no rows', () => {
  expect(checkSchedule({ days: [{ day: '<day as written>', start: 'HH:MM', end: 'HH:MM' }] }, true)).toEqual([]);
});

test('one missing copy leaves the pair blank', () => {
  const day = 'Mon 10/12';
  expect(checkSchedule({ days: [{ day, start_written: '9:00', start: '09:00', end: '17:00' }] }, true))
    .toEqual([{ day, start: '', end: '' }]);
});

