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

const weekdayWords = /\b(?:sunday|monday|tuesday|wednesday|thursday|friday|saturday|sun|mon|tues|tue|weds|wed|thurs|thur|thu|fri|sat)\b\.?/g;

/** A schedule column heading as a date: "Mon 11/30", "Nov 30 (Mon)", "12/1". With no year written it is the one
 * nearest to today, so a January column read in December is next year. A weekday alone is left to resolveDayRef. */
export function scheduleDate(day: string, today: string): string | null {
  const now = dateMillis(today);
  if (now === null) return null;
  const rest = day.toLowerCase().replace(weekdayWords, ' ').replace(/[(),]/g, ' ').replace(/\s+/g, ' ').trim();
  if (!rest || rest === 'today' || rest === 'yesterday') return resolveDayRef(rest || day, today);
  const year = Number(today.slice(0, 4));
  // A written year gives the same date three times.
  const found = [year - 1, year, year + 1].map((guess) => writtenDate(rest, String(guess)))
    .filter((date): date is string => date !== null);
  const gap = (date: string) => Math.abs(dateMillis(date)! - now);
  return found.sort((a, b) => gap(a) - gap(b))[0] ?? null;
}

const lineDateParts = [
  String.raw`\b\d{4}-\d{1,2}-\d{1,2}\b`,
  String.raw`\b((?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?))\b\.?\s+(\d{1,2})(?:st|nd|rd|th)?(?![\d]|:\d)(?:,?\s+(\d{4})\b)?`,
  String.raw`\b(\d{1,2})(?:st|nd|rd|th)?\s+(?:of\s+)?((?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?))\b\.?(?:,?\s+(\d{4})\b)?`,
  String.raw`(?<![\d/])(\d{1,2})/(\d{1,2})(?:/(\d{4}))?(?![\d/])(?!\s*(?:an?\s+)?(?:hours?|hrs?|h\b|days?|of\b))`,
  String.raw`\b(\d{1,2})-(\d{1,2})-(\d{4})\b`,
];

/**
 * The dates a typed shift line writes out, each with the dates it can mean: one for 2026-11-02, Nov 2 or 2 November,
 * two for a number date such as 11/02. A weekday alone is not a written date, "1/2 hour" is not one, and "may" counts
 * as a month only with its capital.
 */
export function lineDates(line: string, today: string): string[][] {
  const found: string[][] = [];
  const year = today.slice(0, 4);
  for (const hit of line.matchAll(new RegExp(lineDateParts.map((part) => `(?:${part})`).join('|'), 'gi'))) {
    const [text, m1, d1, y1, d2, m2, y2, a, c, y3, e, f, y4] = hit;
    const month = m1 ?? m2;
    let readings: Array<string | null>;
    if (month) {
      if (month.toLowerCase() === 'may' && month !== 'May') continue;
      const written = y1 ?? y2;
      readings = [writtenDate(`${month} ${d1 ?? d2}${written ? ` ${written}` : ''}`, year)];
    } else if (a ?? e) {
      const first = (a ?? e)!;
      const second = (c ?? f)!;
      const written = y3 ?? y4 ?? year;
      readings = [calendarDate(written, Number(first), second), calendarDate(written, Number(second), first)];
    } else readings = [writtenDate(text)];
    const dates = [...new Set(readings.filter((date): date is string => date !== null))];
    if (dates.length) found.push(dates);
  }
  return found;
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
