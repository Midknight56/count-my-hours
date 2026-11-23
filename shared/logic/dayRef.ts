const DAY_MS = 86_400_000;
const weekdays = ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday'];
const months = ['january', 'february', 'march', 'april', 'may', 'june', 'july', 'august', 'september', 'october', 'november', 'december'];

export function dateMillis(date: string): number | null {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return null;
  const ms = Date.parse(date + 'T00:00:00Z');
  return Number.isFinite(ms) && new Date(ms).toISOString().slice(0, 10) === date ? ms : null;
}

export function addDays(date: string, days: number): string {
  const ms = dateMillis(date);
  if (ms === null) throw new RangeError('Invalid date');
  return new Date(ms + days * DAY_MS).toISOString().slice(0, 10);
}

export function weekday(date: string): number {
  const ms = dateMillis(date);
  if (ms === null) throw new RangeError('Invalid date');
  return new Date(ms).getUTCDay();
}

function calendarDate(year: string, month: number, day: string): string | null {
  const date = `${year}-${String(month).padStart(2, '0')}-${day.padStart(2, '0')}`;
  return dateMillis(date) === null ? null : date;
}

export function writtenDate(text: string, currentYear?: string): string | null {
  const word = text.trim().toLowerCase();
  if (dateMillis(word) !== null) return word;
  const ymd = /^(\d{4})[/-](\d{1,2})[/-](\d{1,2})$/.exec(word);
  if (ymd) return calendarDate(ymd[1], Number(ymd[2]), ymd[3]);
  const numeric = /^(\d{1,2})[/-](\d{1,2})(?:[/-](\d{4}))?$/.exec(word);
  if (numeric) {
    const year = numeric[3] ?? currentYear;
    return year ? calendarDate(year, Number(numeric[1]), numeric[2]) : null;
  }
  const monthFirst = /^([a-z]+)\.?\s+(\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(\d{4}))?$/.exec(word);
  const dayFirst = /^(\d{1,2})(?:st|nd|rd|th)?\s+([a-z]+)\.?(?:,?\s+(\d{4}))?$/.exec(word);
  if (!monthFirst && !dayFirst) return null;
  const name = monthFirst?.[1] ?? dayFirst![2];
  const day = monthFirst?.[2] ?? dayFirst![1];
  const year = (monthFirst ?? dayFirst)![3] ?? currentYear;
  const month = months.findIndex((item) => item === name || item.slice(0, 3) === name) + 1;
  return year && month ? calendarDate(year, month, day) : null;
}

export function resolveDayRef(ref: string, today: string): string | null {
  if (dateMillis(today) === null) return null;
  const word = ref.trim().toLowerCase();
  if (word === 'today') return today;
  if (word === 'yesterday') return addDays(today, -1);
  const day = weekdays.findIndex((item) => word === item);
  if (day >= 0) return addDays(today, -((weekday(today) - day + 7) % 7));
  return writtenDate(word, today.slice(0, 4));
}
