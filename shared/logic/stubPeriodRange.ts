import { writtenDate } from './dayRef';
import rules from '../tables/stub_period_ranges.json';

const ranges = rules.patterns.map((pattern) => new RegExp(pattern, 'gi'));

/** The quote must cover the endpoint itself. Its year comes only from that same written range. */
export function datedByRange(text: string, quote: string, value: string, side: 'start' | 'end'): string | null {
  const covered = (from: number, to: number) => {
    for (let at = text.indexOf(quote); at >= 0 && at <= from; at = text.indexOf(quote, at + 1)) {
      if (at + quote.length >= to) return true;
    }
    return false;
  };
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
    if (writtenDate(value, date.slice(0, 4)) === date && covered(offset, offset + words.length)) dates.add(date);
  }
  return dates.size === 1 ? [...dates][0]! : null;
}
