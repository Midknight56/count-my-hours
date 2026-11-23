import strings from '../tables/strings.domain.en.json';
import { centsFromRatio, payTotals, type OvertimeRule, type PayTotals } from './overtime';
import type { Period } from './periods';
import { roundShift, type RoundingMinutes, type TimedShift } from './time';

export interface StubTotals {
  regular_minutes: number | null;
  overtime_minutes: number | null;
  gross_cents: number | null;
}

function hours(minutes: number): string {
  return new Intl.NumberFormat('en', { maximumFractionDigits: 2 }).format(minutes / 60);
}

function amount(cents: number, currency: string): string {
  return new Intl.NumberFormat('en-US', {
    style: 'currency', currency, minimumFractionDigits: 2, maximumFractionDigits: 2,
  }).format(cents / 100);
}

export function checkGap(logged: number, expectedGross: number, stub: StubTotals, rateCents: number, currency: string) {
  if (stub.regular_minutes === null || stub.overtime_minutes === null) {
    return { state: 'cannot_tell' as const, logged_minutes: logged, expected_gross_cents: expectedGross,
      paid_minutes: null, gap_minutes: null, gap_money_cents: null, line: strings['s09.cannot_tell'] };
  }
  const paid = stub.regular_minutes + stub.overtime_minutes;
  const gap = logged - paid;
  const money = stub.gross_cents === null
    ? centsFromRatio(BigInt(gap) * BigInt(rateCents), 60n)
    : expectedGross - stub.gross_cents;
  const state = Math.abs(gap) < 3 ? 'match' : gap > 0 ? 'short' : 'over';
  const values = { paid: hours(paid), logged: hours(logged), money: amount(Math.abs(money), currency) };
  const key = state === 'match' ? 's09.match' : money === 0 ? 's09.hours_only' : money > 0 ? 's09.short' : 's09.over';
  const line = strings[key].replace(/\{(paid|logged|money)\}/g, (_, name: keyof typeof values) => values[name]);
  return { state, logged_minutes: logged, expected_gross_cents: expectedGross,
    paid_minutes: paid, gap_minutes: gap, gap_money_cents: money, line };
}

export function roundedPay(
  shifts: readonly TimedShift[], weekStart: number, rule: OvertimeRule, rateCents: number,
  rounding: RoundingMinutes, timeZone?: string, period?: Period,
) {
  const rounded = shifts.filter((shift) => !shift.planned && !shift.struck)
    .map((shift) => roundShift(shift, rounding, timeZone));
  if (rounded.some((shift) => shift === null)) return null;
  const worked = rounded.filter((shift): shift is TimedShift => shift !== null && Date.parse(shift.start) < Date.parse(shift.end));
  return payTotals(worked, weekStart, rule, rateCents, timeZone, period);
}

export function roundingLine(totals: PayTotals | null, rounding: RoundingMinutes, currency: string): string {
  if (!totals) return strings['s09.rounding_unavailable'];
  const values = { minutes: rounding, hours: hours(totals.logged_minutes), money: amount(totals.expected_gross_cents, currency) };
  return strings['s09.rounding'].replace(/\{(minutes|hours|money)\}/g, (_, name: keyof typeof values) => String(values[name]));
}
