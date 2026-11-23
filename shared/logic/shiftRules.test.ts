import { expect, it } from 'vitest';
import fixtures from '../fixtures/logic/shift_rules.json';
import { readShiftByRules } from './shiftRules';

it.each(fixtures.cases)('$name', ({ line, today, zone, expected }) => {
  expect(readShiftByRules(line, today, zone)).toEqual(expected);
});
