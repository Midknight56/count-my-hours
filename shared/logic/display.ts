import strings from '../tables/strings.domain.en.json';

// Fixed English forms, written by hand so web, Android and iOS print the same words (no locale library spacing).
const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

function parts(date: string) {
  const match = /^(\d{4})-(\d{2})-(\d{2})/.exec(date);
  if (!match) throw new RangeError(`Not a date: ${date}`);
  const [, year, month, day] = match;
  const m = Number(month);
  if (m < 1 || m > 12) throw new RangeError(`Not a date: ${date}`);
  return { year, month: months[m - 1], day: String(Number(day)) };
}

const range = (start: string, end: string) => strings.range.replace('{start}', start).replace('{end}', end);

/** "Nov 9" */
export function formatDay(date: string): string {
  const { month, day } = parts(date);
  return `${month} ${day}`;
}

/** "Nov 2 to Nov 15"; the years show only when the range crosses a year; one day shows once. */
export function formatDateRange(start: string, end: string): string {
  if (start.slice(0, 10) === end.slice(0, 10)) return formatDay(start);
  const a = parts(start);
  const b = parts(end);
  if (a.year !== b.year) return range(`${a.month} ${a.day}, ${a.year}`, `${b.month} ${b.day}, ${b.year}`);
  return range(formatDay(start), formatDay(end));
}

/** "9:00 AM", read from the wall time written on the stamp (its own offset), so a clock change night stays right. */
export function formatTime(stamp: string): string {
  const match = /T(\d{2}):(\d{2})/.exec(stamp);
  if (!match) throw new RangeError(`Not a time: ${stamp}`);
  const hour = Number(match[1]);
  const half = hour < 12 ? 'AM' : 'PM';
  const twelve = hour % 12 === 0 ? 12 : hour % 12;
  return `${twelve}:${match[2]} ${half}`;
}

/** "9:00 AM to 5:30 PM" */
export function formatTimeRange(start: string, end: string): string {
  return range(formatTime(start), formatTime(end));
}

/** "Week of Nov 9" */
export function formatWeekOf(date: string): string {
  return strings['s09.week'].replace('{date}', formatDay(date));
}
