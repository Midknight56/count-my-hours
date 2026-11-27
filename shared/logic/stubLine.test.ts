import { describe, expect, it } from 'vitest';
import { checkStub, type StubAnswer } from './stubCheck';
import shared from '../fixtures/logic/stub_line_cases.json';

it('local stub checks use overtime labels without changing typed or cloud answers', () => {
  const quote = 'Extra 4 @ 27.75';
  const answer = { regular_hours: { value: 4, quote }, overtime_hours: { value: 4, quote },
    rate: { value: 27.75, quote } } as StubAnswer;
  const local = checkStub(answer, undefined, true);
  expect(local.regular_minutes).toBeNull();
  expect(local.rate_cents).toBeNull();
  expect(local.overtime_minutes).toEqual({ value: 240, quote });
  expect(checkStub(answer).regular_minutes?.value).toBe(240);
  expect(checkStub(answer).rate_cents?.value).toBe(2775);
});

it.each([
  ['Gross $1,332.00. Adjusted total pay: $1,350.00.', null],
  ['Gross $1,332.00. Total pay 1332.', 133200],
  ['Gross $1,332.00 YTD Gross $24,100.00', 133200],
  ['Gross $1,332.00. Gross pay (year to date) $24,100.00', 133200],
  ['Gross $1,332.00. Gross $24,100.00 (YTD)', 133200],
] as const)('local gross proposals with source %s', (source, expected) => {
  const answer = { gross: { value: 1332, quote: 'Gross $1,332.00' } } as StubAnswer;
  expect(checkStub(answer, source, true).gross_cents?.value ?? null).toBe(expected);
  expect(checkStub(answer, source).gross_cents?.value).toBe(133200);
});

describe('a pasted stub whose quote is only the label', () => {
  it.each(shared.cases)('$name', ({ source, answer, expected }) => {
    expect(checkStub(answer as StubAnswer, source)).toEqual(expected);
  });

  it('changes nothing for a photo: there is no text to look along', () => {
    const { answer } = shared.cases[0]!;
    expect(Object.values(checkStub(answer as StubAnswer)).filter(Boolean)).toEqual([]);
  });
});
