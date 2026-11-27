import { expect, it } from 'vitest';
import { checkStub, type StubAnswer } from './stubCheck';

function check(source: string, answer: Partial<StubAnswer>) {
  return checkStub({
    period_start: null, period_end: null, regular_hours: null, overtime_hours: null, rate: null, gross: null,
    ...answer,
  }, source, true);
}

it('keeps the source spelling and reads decimal commas without accepting invented date labels', () => {
  const source = 'From 01.10.2026 to 14.10.2026, regular hours: 72, hourly rate: 18,50, gross pay: 1332,00';
  expect(check(source, {
    period_start: { value: '01.10.2026', quote: 'Pay Period Start 01.10.2026' },
    regular_hours: { value: 72, quote: 'Regular Hours 72' },
    rate: { value: 18.5, quote: 'Hourly Rate 18,50' },
    gross: { value: 1332, quote: 'Gross Pay 1332,00' },
  })).toMatchObject({
    period_start: null,
    regular_minutes: { value: 4320, quote: 'regular hours: 72' },
    rate_cents: { value: 1850, quote: 'hourly rate: 18,50' },
    gross_cents: { value: 133200, quote: 'gross pay: 1332,00' },
  });
});

it('finds rates, gross wages and dates with label colons', () => {
  const source = 'Hourly Rate: 21.00\nHours Worked: 37.5\nGross Wages: 787.50\nPeriod Start: 2026-10-05\nPeriod End: 2026-10-11';
  expect(check(source, {
    rate: { value: 21, quote: 'Hourly Rate 21.00' },
    gross: { value: 787.5, quote: 'Gross Wages 787.50' },
    period_start: { value: '2026-10-05', quote: 'Period Start 2026-10-05' },
    period_end: { value: '2026-10-11', quote: 'Period End 2026-10-11' },
  })).toMatchObject({
    rate_cents: { value: 2100, quote: 'Hourly Rate: 21.00' },
    gross_cents: { value: 78750, quote: 'Gross Wages: 787.50' },
    period_start: { value: '2026-10-05', quote: 'Period Start: 2026-10-05' },
    period_end: { value: '2026-10-11', quote: 'Period End: 2026-10-11' },
  });
});

it('keeps table spacing and thousands separators but rejects a dropped multiplier', () => {
  const source = 'Regular       72.00     1,332.00\nOvertime 1.5x  4.00       111.00\nGross pay               1,443.00\nOct 1, 2026 - Oct 14, 2026';
  expect(check(source, {
    regular_hours: { value: 72, quote: 'Regular 72.00' },
    overtime_hours: { value: 4, quote: 'Overtime 4.00' },
    gross: { value: 1443, quote: 'Gross pay 1,443.00' },
  })).toMatchObject({
    regular_minutes: { value: 4320, quote: 'Regular       72.00' },
    overtime_minutes: null,
    gross_cents: { value: 144300, quote: 'Gross pay               1,443.00' },
  });
});

it('reads French amounts before the currency symbol', () => {
  expect(check('Heures normales 35 Taux 19,00 $ Brut 665,00 $', {
    rate: { value: 19, quote: 'Taux 19,00' },
    gross: { value: 665, quote: 'Brut 665,00' },
  })).toMatchObject({
    rate_cents: { value: 1900, quote: 'Taux 19,00' },
    gross_cents: { value: 66500, quote: 'Brut 665,00' },
  });
});

it('still reads a three-digit group as thousands', () => {
  const quote = 'Gross 1,332';
  expect(check(quote, { gross: { value: 1332, quote } }).gross_cents).toEqual({ value: 133200, quote });
});

it('matches a colon in the model quote to source tabs and checks the source rate context', () => {
  const rate = { value: 21, quote: 'Hourly Rate: 21.00' };
  const quote = 'hourly\t rate\t\t21.00';
  expect(check(quote, { rate }).rate_cents).toEqual({ value: 2100, quote });
  expect(check('Overtime ' + quote, { rate }).rate_cents).toBeNull();
});

it.each(['Hourly Rate\n21.00', 'Hourly Rate = 21.00', 'Rate Hourly 21.00'])(
  'rejects changes beyond the allowed folds in %s',
  (source) => expect(check(source, { rate: { value: 21, quote: 'Hourly Rate 21.00' } }).rate_cents).toBeNull(),
);

it.each(['1.332,00', '1,332,00', '1332,0000', '1332,0'])('rejects unsupported comma format %s', (amount) => {
  const quote = 'Gross ' + amount;
  expect(check(quote, { gross: { value: 1332, quote } }).gross_cents).toBeNull();
});
