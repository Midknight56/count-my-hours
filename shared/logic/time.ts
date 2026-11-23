import { addDays, dateMillis } from './dayRef';

export interface TimedShift {
  start: string;
  end: string;
  unpaid_break_min: number;
  planned?: boolean;
  struck?: boolean;
}

const MINUTE_MS = 60_000;

function offsetMinutes(offset: string): number {
  if (offset === 'Z') return 0;
  const minutes = Number(offset.slice(1, 3)) * 60 + Number(offset.slice(4));
  return offset[0] === '-' ? -minutes : minutes;
}

function stamp(text: string) {
  const parts = /^(\d{4}-\d{2}-\d{2})T(?:[01]\d|2[0-3]):[0-5]\d:00(?:\.0+)?(Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$/.exec(text);
  if (!parts || dateMillis(parts[1]) === null) return null;
  return { date: parts[1], minute: Date.parse(text) / MINUTE_MS, offset: offsetMinutes(parts[2]) };
}

function shiftBounds(shift: TimedShift) {
  const start = stamp(shift.start);
  const end = stamp(shift.end);
  const pause = shift.unpaid_break_min;
  if (!start || !end || !Number.isSafeInteger(pause) || pause < 0) return null;
  const elapsed = end.minute - start.minute;
  return elapsed > 0 && pause <= elapsed ? { start, end, elapsed } : null;
}

export function shiftMinutes(shift: TimedShift): number | null {
  const bounds = shiftBounds(shift);
  return bounds ? bounds.elapsed - shift.unpaid_break_min : null;
}

function zoneClock(timeZone: string) {
  const format = new Intl.DateTimeFormat('sv-SE', {
    timeZone, year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
  });
  return (minute: number) => {
    const local = format.format(minute * MINUTE_MS).replace(' ', 'T');
    const offset = Date.parse(local + ':00Z') / MINUTE_MS - minute;
    return { date: local.slice(0, 10), offset };
  };
}

function midnight(date: string, offset: number, clock?: ReturnType<typeof zoneClock>): number {
  const local = dateMillis(date)! / MINUTE_MS;
  if (!clock) return local - offset;
  // Find the first minute on the new date, even where a clock change skips midnight.
  let low = local - 24 * 60;
  let high = local + 24 * 60;
  while (high - low > 1) {
    const middle = Math.floor((low + high) / 2);
    if (clock(middle).date < date) low = middle;
    else high = middle;
  }
  return high;
}

/** Split worked minutes by local date. Use the work zone when a shift spans an offset change. */
export function splitShiftDays(shift: TimedShift, timeZone?: string): Array<{ date: string; minutes: number }> | null {
  const bounds = shiftBounds(shift);
  if (!bounds) return null;
  const { start, end, elapsed } = bounds;
  const clock = timeZone ? zoneClock(timeZone) : undefined;
  const firstDay = clock?.(start.minute).date ?? start.date;
  const lastDay = clock?.(end.minute - 1).date
    ?? (shift.end.slice(11, 16) === '00:00' ? addDays(end.date, -1) : end.date);
  const work = elapsed - shift.unpaid_break_min;
  const days: Array<{ date: string; minutes: number }> = [];
  let previousWork = 0;
  for (let date = firstDay; date <= lastDay; date = addDays(date, 1)) {
    const boundary = date === lastDay ? end.minute : midnight(addDays(date, 1), start.offset, clock);
    // No break time of day is recorded. Share the break in proportion to elapsed time.
    const cumulativeWork = Math.round((boundary - start.minute) * work / elapsed);
    days.push({ date, minutes: cumulativeWork - previousWork });
    previousWork = cumulativeWork;
  }
  return days;
}

export type RoundingMinutes = 0 | 5 | 6 | 15;

function printStamp(minute: number, offset: number): string {
  const local = new Date((minute + offset) * MINUTE_MS).toISOString().slice(0, 19);
  const hour = String(Math.floor(Math.abs(offset) / 60)).padStart(2, '0');
  const min = String(Math.abs(offset) % 60).padStart(2, '0');
  return `${local}${offset < 0 ? '-' : '+'}${hour}:${min}`;
}

/** Turn a local picker time into a timestamp. A skipped or repeated minute requires a picker. */
export function localStamp(date: string, time: string, zone: string): string | null {
  if (!/^(?:[01]\d|2[0-3]):[0-5]\d$/.test(time) || dateMillis(date) === null) return null;
  const local = Date.parse(`${date}T${time}:00Z`) / MINUTE_MS;
  if (/^(?:Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$/.test(zone)) {
    const offset = offsetMinutes(zone);
    return printStamp(local - offset, offset);
  }
  const clock = zoneClock(zone);
  const offsets = new Set([clock(local - 1440).offset, clock(local).offset, clock(local + 1440).offset]);
  const possible = [...offsets].filter((offset) => clock(local - offset).offset === offset);
  if (possible.length !== 1) return null;
  return printStamp(local - possible[0], possible[0]);
}

export function roundShift(shift: TimedShift, step: RoundingMinutes, timeZone?: string): TimedShift | null {
  const bounds = shiftBounds(shift);
  if (!bounds) return null;
  if (!step) return shift;
  const clock = timeZone ? zoneClock(timeZone) : undefined;
  const round = ({ minute, offset }: NonNullable<ReturnType<typeof stamp>>) => {
    const at = Math.round((minute + offset) / step) * step - offset;
    return { at, stamp: printStamp(at, clock?.(at).offset ?? offset) };
  };
  const start = round(bounds.start);
  const end = round(bounds.end);
  const elapsed = end.at - start.at;
  if (elapsed < shift.unpaid_break_min) return null;
  return { ...shift, start: start.stamp, end: end.stamp };
}
