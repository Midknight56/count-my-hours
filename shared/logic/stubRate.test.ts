import { expect, test } from 'vitest';
import { checkStub, type StubAnswer } from './stubCheck';
import fixtures from '../fixtures/logic/stub_rates.json';

test.each(fixtures.cases)('$name', ({ answer, source, field, expected }) => {
  expect(checkStub(answer as StubAnswer, source ?? undefined)[field as keyof ReturnType<typeof checkStub>]).toEqual(expected);
});
