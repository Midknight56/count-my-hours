import { checkGap, roundedPay, roundingLine, type StubTotals } from '@shared/logic/gap';
import { payTotals, type OvertimeRule } from '@shared/logic/overtime';
import type { Period } from '@shared/logic/periods';
import type { Shift } from '@shared/logic/record';
import type { RoundingMinutes } from '@shared/logic/time';
import type { HoursWorkspace, Stub, StubVerdict } from '../data/hours';

interface VerdictInput {
  shifts: Shift[];
  period: Period | null;
  weekStart: number;
  rule: OvertimeRule;
  rateCents: number;
  currency: string;
  rounding: RoundingMinutes;
  timeZone?: string;
  stub: StubTotals;
}

export const hours = (minutes: number) => new Intl.NumberFormat('en', { maximumFractionDigits: 2 }).format(minutes / 60);
export const money = (cents: number, currency: string) =>
  new Intl.NumberFormat('en-US', { style: 'currency', currency, minimumFractionDigits: 2, maximumFractionDigits: 2 }).format(cents / 100);

export function verdictView({ shifts, period, weekStart, rule, rateCents, currency, rounding, timeZone, stub }: VerdictInput) {
  const relevant = period ? shifts : [];
  const totals = payTotals(relevant, weekStart, rule, rateCents, timeZone, period ?? undefined);
  const gap = checkGap(totals.logged_minutes, totals.expected_gross_cents,
    period ? stub : { regular_minutes: null, overtime_minutes: null, gross_cents: null }, rateCents, currency);
  return {
    ...gap, totals, overtimeMinutes: totals.overtime_minutes,
    roundingLine: roundingLine(roundedPay(relevant, weekStart, rule, rateCents, rounding, timeZone, period ?? undefined), rounding, currency),
  };
}

export function stubVerdict(workspace: HoursWorkspace, shifts: Shift[], stub: Pick<Stub,
  'period_start' | 'period_end' | 'regular_hours' | 'overtime_hours' | 'gross'>) {
  return verdictView({
    shifts, period: stub.period_start && stub.period_end && stub.period_start <= stub.period_end
      ? { start: stub.period_start, end: stub.period_end } : null,
    weekStart: workspace.week_start, rule: workspace.ot_rule, rateCents: Math.round(workspace.rate * 100),
    currency: workspace.currency, rounding: workspace.rounding_min,
    stub: {
      regular_minutes: stub.regular_hours === null ? null : Math.round(stub.regular_hours * 60),
      overtime_minutes: stub.overtime_hours === null ? null : Math.round(stub.overtime_hours * 60),
      gross_cents: stub.gross === null ? null : Math.round(stub.gross * 100),
    },
  });
}

export function savedVerdict(v: ReturnType<typeof stubVerdict>): StubVerdict {
  return {
    logged_hours: v.logged_minutes / 60,
    paid_hours: v.paid_minutes === null ? null : v.paid_minutes / 60,
    gap_hours: v.gap_minutes === null ? null : v.gap_minutes / 60,
    expected_gross: v.expected_gross_cents / 100,
    gap_money: v.gap_money_cents === null ? null : v.gap_money_cents / 100,
    state: v.state as StubVerdict['state'],
  };
}
