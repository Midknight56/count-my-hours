import { addDays, weekday } from './dayRef';
import type { Period } from './periods';
import { splitShiftDays, type TimedShift } from './time';

export type OvertimeRule = { kind: 'none' } | { kind: 'weekly' | 'daily'; threshold_hours: number; multiplier: number };
type Minutes = { logged_minutes: number; regular_minutes: number; overtime_minutes: number };
export type WorkWeek = Minutes & { start: string };
export type PayTotals = Minutes & { weeks: WorkWeek[]; expected_gross_cents: number };

function emptyMinutes(): Minutes {
  return { logged_minutes: 0, regular_minutes: 0, overtime_minutes: 0 };
}

/** Round only when converting the exact calculation to whole cents. */
export function centsFromRatio(numerator: bigint, denominator: bigint): number {
  const abs = numerator < 0n ? -numerator : numerator;
  const whole = (abs * 2n + denominator) / (denominator * 2n);
  const cents = Number(numerator < 0n ? -whole : whole);
  if (!Number.isSafeInteger(cents)) throw new RangeError('Money out of range');
  return cents;
}

export function expectedGross(regular: number, overtime: number, rateCents: number, multiplier: number): number {
  if (!Number.isSafeInteger(rateCents) || rateCents < 0 || !Number.isFinite(multiplier) || multiplier < 0) {
    throw new RangeError('Invalid rate or multiplier');
  }
  const [mantissa, exponent = '0'] = String(multiplier).split('e');
  const [whole, fraction = ''] = mantissa.split('.');
  const places = fraction.length - Number(exponent);
  const scale = 10n ** BigInt(Math.max(0, places));
  const factor = BigInt(whole + fraction) * 10n ** BigInt(Math.max(0, -places));
  const weighted = BigInt(regular) * scale + BigInt(overtime) * factor;
  return centsFromRatio(weighted * BigInt(rateCents), 60n * scale);
}

export function payTotals(
  shifts: readonly TimedShift[], weekStart: number, rule: OvertimeRule, rateCents: number,
  timeZone?: string, period?: Period,
): PayTotals {
  if (!Number.isInteger(weekStart) || weekStart < 0 || weekStart > 6) throw new RangeError('Invalid week start');
  const days = new Map<string, number>();
  for (const shift of shifts) {
    if (shift.planned || shift.struck) continue;
    const parts = splitShiftDays(shift, timeZone);
    if (!parts) throw new RangeError('Invalid shift');
    for (const { date, minutes } of parts) days.set(date, (days.get(date) ?? 0) + minutes);
  }
  const totals = emptyMinutes();
  const weeks = new Map<string, WorkWeek>();
  const threshold = rule.kind === 'none' ? Infinity : Math.round(rule.threshold_hours * 60);
  if (rule.kind !== 'none' && (!Number.isSafeInteger(threshold) || threshold < 0)) throw new RangeError('Invalid overtime threshold');
  let priorWeek = '';
  let priorMinutes = 0;
  for (const date of [...days.keys()].sort()) {
    const logged = days.get(date)!;
    const start = addDays(date, -((weekday(date) - weekStart + 7) % 7));
    if (start !== priorWeek) priorMinutes = 0;
    const available = rule.kind === 'weekly' ? Math.max(0, threshold - priorMinutes) : threshold;
    const regular = Math.min(available, logged);
    const overtime = logged - regular;
    priorWeek = start;
    priorMinutes += logged;
    if (period && (date < period.start || date > period.end)) continue;
    const week = weeks.get(start) ?? { start, ...emptyMinutes() };
    for (const bucket of [week, totals]) {
      bucket.logged_minutes += logged;
      bucket.regular_minutes += regular;
      bucket.overtime_minutes += overtime;
    }
    weeks.set(start, week);
  }
  const gross = expectedGross(totals.regular_minutes, totals.overtime_minutes, rateCents, rule.kind === 'none' ? 1 : rule.multiplier);
  return { ...totals, weeks: [...weeks.values()], expected_gross_cents: gross };
}
