import { expect, it } from 'vitest';
import bank from '../fixtures/phone-bank/stub.json';
import { checkStub, type StubAnswer } from './stubCheck';

it('refuses the regular hours in cmh-stub-05 as a rate', () => {
  const row = bank.cases.find(({ id }) => id === 'cmh-stub-05')!;
  const raw = bank.answers['cmh-stub-05'][row.replies[0]!]!;
  const answer = JSON.parse(raw.replace(/^```json\n|\n```$/g, '')) as StubAnswer;
  answer.rate = { value: 72, quote: 'Regular 72.00' };
  expect(checkStub(answer, row.input.text, true).rate_cents).toBeNull();
  expect(checkStub({ ...answer, gross: null }, row.input.text, true).rate_cents).toBeNull();
});

it.each([
  ['Regular 32 hrs @ 20.00 = 640.00', '20.00', 20, 2000],
  ['72 regular hours at $18.50', '$18.50', 18.5, 1850],
  ['Hrs 7Z rte 18.5O grss 1332', 'rte 18.5', 18.5, 1850],
  ['Pay $18.50/hr', '$18.50/hr', 18.5, 1850],
  ['Taux 19,00 $', 'Taux 19,00 $', 19, 1900],
  ['RATE:   18.50', '18.50', 18.5, 1850],
  ['RATE:    18.50', '18.50', 18.5, null],
  ['Rate\r\n18.50', '18.50', 18.5, null],
  ['Prorate 18.50', '18.50', 18.5, null],
  ['72 regular hours at $18.50', 'hours at $18.50', 18.5, null],
  ['18.50\nrate 18.50', '18.50', 18.5, 1850],
  ['Regular 18.50 /hr', 'Regular 18.50', 18.5, null],
  [undefined, 'Regular 18.50', 18.5, null],
  [undefined, 'Tarifa 18.50', 18.5, 1850],
] as const)('checks rate evidence from %s with quote %s', (source, quote, value, expected) => {
  const answer: StubAnswer = {
    period_start: null, period_end: null, regular_hours: null, overtime_hours: null, gross: null,
    rate: { value, quote },
  };
  expect(checkStub(answer, source, true).rate_cents?.value ?? null).toBe(expected);
});
