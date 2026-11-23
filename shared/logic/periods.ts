import { addDays, dateMillis } from './dayRef';

export type PeriodKind = 'weekly' | 'biweekly' | 'semimonthly' | 'monthly';
export interface Period { start: string; end: string }

function monthAnchor(month: string, day: number): string {
  return `${month}-${String(Math.min(day, Number(addDays(nextMonth(month) + '-01', -1).slice(8)))).padStart(2, '0')}`;
}

function nextMonth(month: string): string {
  return addDays(month + '-01', 32).slice(0, 7);
}

export function periodFor(date: string, kind: PeriodKind, anchor: string): Period {
  const value = dateMillis(date);
  const first = dateMillis(anchor);
  if (value === null || first === null) throw new RangeError('Invalid pay period date');
  if (kind === 'weekly' || kind === 'biweekly') {
    const days = kind === 'weekly' ? 7 : 14;
    const elapsedDays = (value - first) / 86_400_000;
    const start = addDays(anchor, Math.floor(elapsedDays / days) * days);
    return { start, end: addDays(start, days - 1) };
  }
  const month = date.slice(0, 7);
  if (kind === 'semimonthly') {
    return date.slice(8) <= '15'
      ? { start: month + '-01', end: month + '-15' }
      : { start: month + '-16', end: addDays(nextMonth(month) + '-01', -1) };
  }
  const anchorDay = Number(anchor.slice(8));
  const thisAnchor = monthAnchor(month, anchorDay);
  const startMonth = date < thisAnchor ? addDays(month + '-01', -1).slice(0, 7) : month;
  return {
    start: monthAnchor(startMonth, anchorDay),
    end: addDays(monthAnchor(nextMonth(startMonth), anchorDay), -1),
  };
}
