import { expect, it } from 'vitest';
import rulePack from '@shared/rules/us-federal.json';
import { formatDateRange, formatDay, formatTimeRange, formatWeekOf } from '@shared/logic/display';

const modules = import.meta.glob<{
  payPeriodLabel: (start: string, end: string) => string;
  verdictWeekLabel: (date: string) => string;
  payrollPeriodSlot: (start: string, end: string) => string;
  ruleReadLabel: (date: string) => string;
  shiftTimeLabel: (start: string, end: string) => string;
}>('../../src/logic/hoursDates.ts');

it('uses the shared date and time forms in the domain views', async () => {
  const load = modules['../../src/logic/hoursDates.ts'];
  expect(load, 'domain date presentation is missing').toBeTypeOf('function');
  const dates = await load!();
  const start = '2026-11-02';
  const end = '2026-11-15';
  const week = '2026-11-09';
  const read = rulePack[0]!.read_date;
  const first = '2026-11-09T09:00:00-05:00';
  const last = '2026-11-09T17:30:00-05:00';
  const values = [
    dates.payPeriodLabel(start, end), dates.verdictWeekLabel(week), dates.payrollPeriodSlot(start, end),
    dates.ruleReadLabel(read), dates.shiftTimeLabel(first, last),
  ];
  expect(values).toEqual([
    formatDateRange(start, end), formatWeekOf(week), formatDateRange(start, end),
    'Read on ' + formatDay(read), formatTimeRange(first, last),
  ]);
  expect(values.join('\n')).not.toMatch(/\d{4}-\d{2}-\d{2}|\p{L}\s*[\u2010-\u2015-]\s*\p{L}/u);
});
