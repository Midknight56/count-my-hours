import { expect, test } from 'vitest';
import { checkStub, type StubAnswer } from './stubCheck';
import fixtures from '../fixtures/logic/stub_period_ranges.json';

test.each(fixtures.cases)('$name', ({ answer, source, device, side, expected }) => {
  const checked = checkStub(answer as StubAnswer, source ?? undefined, device);
  expect(checked[side as 'period_start' | 'period_end']).toEqual(expected);
});
