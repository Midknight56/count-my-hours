import { checkStub, type StubAnswer } from '@shared/logic/stubCheck';
import type { StubFields } from '../data/hours';

export const stubKeys = ['period_start', 'period_end', 'regular_hours', 'overtime_hours', 'rate', 'gross'] as const;
export const stubLabels = ['period_start', 'period_end', 'regular', 'overtime', 'rate', 'gross'] as const;
export type StubInputs = Record<typeof stubKeys[number], string>;
export const emptyStub: StubInputs = { period_start: '', period_end: '', regular_hours: '', overtime_hours: '', rate: '', gross: '' };

export function typedStub(fields: Partial<StubInputs>) {
  function numeric(key: 'regular_hours' | 'overtime_hours' | 'rate' | 'gross') {
    const quote = fields[key]?.trim();
    return quote ? { value: Number(quote), quote } : null;
  }
  const checked = checkStub({
    period_start: fields.period_start ? { value: fields.period_start, quote: fields.period_start } : null,
    period_end: fields.period_end ? { value: fields.period_end, quote: fields.period_end } : null,
    regular_hours: numeric('regular_hours'), overtime_hours: numeric('overtime_hours'), rate: numeric('rate'), gross: numeric('gross'),
  });
  return {
    period_start: checked.period_start?.value ?? null,
    period_end: checked.period_end?.value ?? null,
    regular_minutes: checked.regular_minutes?.value ?? null,
    overtime_minutes: checked.overtime_minutes?.value ?? null,
    rate_cents: checked.rate_cents?.value ?? null,
    gross_cents: checked.gross_cents?.value ?? null,
  };
}

export function stubFields(inputs: StubInputs): StubFields {
  const { period_start, period_end, regular_minutes, overtime_minutes, rate_cents, gross_cents } = typedStub(inputs);
  return {
    period_start, period_end,
    regular_hours: regular_minutes === null ? null : regular_minutes / 60,
    overtime_hours: overtime_minutes === null ? null : overtime_minutes / 60,
    rate: rate_cents === null ? null : rate_cents / 100,
    gross: gross_cents === null ? null : gross_cents / 100,
  };
}
