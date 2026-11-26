import { addDays, writtenDate } from './dayRef';
import rules from '../tables/stub_period_ranges.json';

const ranges = rules.patterns.map((pattern) => new RegExp(pattern, 'gi'));
const slashToken = String.raw`(?<![\d/])\d{1,2}/\d{1,2}/\d{4}(?![\d/])`;
const slashDate = new RegExp(`^${slashToken}$`);
const slashDatesInText = new RegExp(slashToken, 'g');
const slashRange = new RegExp(`(${slashToken})\\s*(?:[-–—]|\\b(?:to|through|thru|until)\\b)\\s*(${slashToken})`, 'gi');

type Endpoint = { value: string; quote: string } | null;
type Period = [Endpoint, Endpoint];

function slashParts(token: string) {
  return token.split('/').map(Number);
}

function slashDates(first: string, last: string): [string, string] | null {
  const [a, b, y] = slashParts(first);
  const [c, d, z] = slashParts(last);
  const dayFirst = a > 12 || c > 12;
  const monthFirst = b > 12 || d > 12;
  if (dayFirst === monthFirst || y === 0 || z === 0) return null;
  const date = (year: number, a: number, b: number) =>
    writtenDate(`${String(year).padStart(4, '0')}/${dayFirst ? b : a}/${dayFirst ? a : b}`);
  const start = date(y, a, b);
  const end = date(z, c, d);
  return start && end && start < end && start >= addDays(end, -62) ? [start, end] : null;
}

function covers(text: string, quote: string, from: number, length: number) {
  if (!quote.trim()) return false;
  for (let at = text.indexOf(quote); at >= 0 && at <= from; at = text.indexOf(quote, at + 1)) {
    if (at + quote.length >= from + length) return true;
  }
  return false;
}

/** Undefined means the answer does not refer to a slash date range. */
export function slashPeriod(fields: Period, text?: string): Period | undefined {
  const evidence = text ?? fields.map((field) => field?.quote ?? '').join('\n\n');
  const candidates = new Map<string, { tokens: [string, string]; supported: boolean[] }>();
  function add(tokens: [string, string], supported: boolean[]) {
    if (!supported.some(Boolean)) return;
    const key = tokens.map((token) => slashParts(token).join('/')).join(' to ');
    const prior = candidates.get(key);
    candidates.set(key, { tokens, supported: supported.map((value, i) => value || !!prior?.supported[i]) });
  }
  for (const match of evidence.matchAll(slashRange)) {
    const [whole, first, last] = match;
    add([first, last], fields.map((field, i) => !!field &&
      covers(evidence, field.quote, match.index + (i === 0 ? 0 : whole.length - last.length),
        (i === 0 ? first : last).length)));
  }
  if (!candidates.size && text === undefined) {
    // A photo answer can quote the two requested period endpoints separately.
    const tokens = fields.map((field) => [...(field?.quote ?? '').matchAll(slashDatesInText)]);
    if (tokens[0].length === 1 && tokens[1].length === 1) add([tokens[0][0][0], tokens[1][0][0]], [true, true]);
  }
  if (!candidates.size) return;
  if (candidates.size !== 1) return [null, null];
  const { tokens, supported } = [...candidates.values()][0];
  const dates = slashDates(...tokens);
  if (!dates) return [null, null];
  const checked = (i: 0 | 1) => {
    const field = fields[i];
    if (!supported[i] || !field) return null;
    const value = field.value.trim();
    const sameDate = slashDate.test(value)
      ? slashParts(value).join('/') === slashParts(tokens[i]).join('/') : writtenDate(value) === dates[i];
    return sameDate ? { value: dates[i], quote: field.quote } : null;
  };
  return [checked(0), checked(1)];
}

/** The quote must cover the endpoint itself. Its year comes only from that same written range. */
export function datedByRange(text: string, quote: string, value: string, side: 'start' | 'end'): string | null {
  const dates = new Set<string>();
  const shortDay = (words: string) => /^(\d{1,2})(?:st|nd|rd|th)?$/i.exec(words)?.[1]?.padStart(2, '0');
  for (const found of ranges.flatMap((pattern) => [...text.matchAll(pattern)])) {
    const [all, first, firstYear, last, lastYear] = found;
    const from = writtenDate(first, '2000')?.slice(5);
    const to = writtenDate(last, '2000')?.slice(5);
    const firstDay = shortDay(first);
    const lastDay = shortDay(last);
    const start = from ?? (to && firstDay && to.slice(0, 3) + firstDay);
    const end = to ?? (from && lastDay && from.slice(0, 3) + lastDay);
    if (!start || !end) continue;
    const year = firstYear ?? String(Number(lastYear) - Number(start > end)).padStart(4, '0');
    const startDate = writtenDate(year + '-' + start);
    const endDate = writtenDate(lastYear + '-' + end);
    if (!startDate || !endDate || startDate > endDate) continue;
    const date = side === 'start' ? startDate : endDate;
    const words = side === 'start' ? first : last;
    // Use the match's offset, so a repeat of the endpoint elsewhere does not lend it evidence.
    const offset = found.index + (side === 'start' ? 0 : all.lastIndexOf(last, all.length - lastYear.length - 1));
    if (writtenDate(value, date.slice(0, 4)) === date && covers(text, quote, offset, words.length)) dates.add(date);
  }
  return dates.size === 1 ? [...dates][0]! : null;
}
