import { expect, test } from 'vitest';
import { checkStub, type StubAnswer } from './stubCheck';

function stub(regularHours: number, rate: number, gross?: number): StubAnswer {
  return {
    period_start: null,
    period_end: null,
    regular_hours: { value: regularHours, quote: `Regular hours ${regularHours}` },
    overtime_hours: null,
    rate: { value: rate, quote: rate === 1332 ? 'Regular pay 1332.00' : `Rate ${rate}` },
    gross: gross === undefined ? null : { value: gross, quote: `Gross ${gross.toFixed(2)}` },
  };
}

test.each([false, true])('refuses regular pay read as the rate (device: %s)', (device) => {
  const answer = stub(72, 1332, 1443);
  const checked = checkStub(answer, undefined, device);

  expect(checked.regular_minutes).toEqual({ value: 4320, quote: answer.regular_hours!.quote });
  expect(checked.gross_cents).toEqual({ value: 144300, quote: answer.gross!.quote });
  expect(checked.rate_cents).toBeNull();
});

test('refuses even a fraction of a cent above gross', () => {
  expect(checkStub(stub(0.02, 0.61, 0.01)).rate_cents).toBeNull();
});

test.each([1332, 1443, undefined])('keeps the rate with gross %s', (gross) => {
  expect(checkStub(stub(72, 18.50, gross)).rate_cents).toEqual({ value: 1850, quote: 'Rate 18.5' });
});

test('keeps the rate when the proposed regular hours are refused', () => {
  const answer = stub(72, 18.50, 1);
  answer.regular_hours!.quote = 'Overtime hours 72';
  const checked = checkStub(answer, undefined, true);

  expect(checked.regular_minutes).toBeNull();
  expect(checked.rate_cents?.value).toBe(1850);
});
