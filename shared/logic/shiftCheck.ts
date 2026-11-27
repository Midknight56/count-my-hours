import { lineDates, addDays, dateMillis, resolveDayRef, weekday } from './dayRef';
import { localStamp, shiftMinutes, type TimedShift } from './time';
import { readWrittenBreak } from './shiftRules';
import { containsDeviceOnly, removeNames, type DeviceOnlyText } from './ruleCheck';

export interface ShiftAnswer {
  shifts: Array<{
    day_ref: string;
    start: string;
    end: string;
    break_min: number;
    quotes: { start: string; end: string; break_min?: string };
  }>;
}

const days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const time24 = /^(?:[01]\d|2[0-3]):[0-5]\d$/;
const writtenTime = /\b(\d{1,2})(?::([0-5]\d))?(?:\s*([ap])\.?m\.?)?(?![\d:]|m\b)/gi;
const timePart = /[\p{L}\p{N}:]/u;
// Keep the names in longest-first order when one contains another. The morning phrases have no day offset.
const relativeDay = new RegExp([
  String.raw`(?<![\p{L}\p{M}\p{N}_])(?:(?:la|esta|esa|aquella|cada|una|toda|alguna|otra|media|de)\s+mañana|`,
  String.raw`(avant[\s\u2010\u2011-]hier|anteayer|antier|antes\s+de\s+ayer|day\s+before\s+yesterday)|(yesterday|hier|ayer)|(today|aujourd['’]hui|hoy)|`,
  String.raw`(après[\s\u2010\u2011-]demain|pasado\s+mañana)|(demain|mañana))(?![\p{L}\p{M}\p{N}_])`,
].join(''), 'gu');
const dayOffsets = [-2, -1, 0, 2, 1];

function relativeDayOffsets(line: string): number[] {
  return Array.from(line.normalize('NFC').toLowerCase().matchAll(relativeDay))
    .flatMap((match) => dayOffsets.filter((_, index) => match[index + 1] !== undefined));
}

// A quote may say a time or a break in words ("eight in the morning", "quarter to five", "forty five minute lunch").
// The checks below read a copy of the quote with the words written as digits; nothing else changes.
const ones = ['one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine'];
const teens = ['ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen'];
const tens = ['twenty', 'thirty', 'forty', 'fifty'];
const tensWord = /\b(twenty|thirty|forty|fifty)(?:[ -](one|two|three|four|five|six|seven|eight|nine))?\b/g;
const smallWord = /\b(one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen)\b/g;

function spokenNumbers(text: string): string {
  return text.toLowerCase()
    .replace(tensWord, (_, ten: string, one?: string) => String((tens.indexOf(ten) + 2) * 10 + ones.indexOf(one ?? '') + 1))
    .replace(smallWord, (word: string) => String(ones.includes(word) ? ones.indexOf(word) + 1 : teens.indexOf(word) + 10));
}

function spokenTimes(quote: string): string {
  return spokenNumbers(quote)
    .replace(/noon|midday/g, '12:00 pm')
    .replace(/midnight/g, '12:00 am')
    .replace(/\b(?:a )?(quarter|half) (past|to) (\d{1,2})\b/g, (whole: string, part: string, way: string, hourText: string) => {
      const hour = Number(hourText);
      if (hour < 1 || hour > 12) return whole;
      if (way === 'past') return `${hour}:${part === 'half' ? '30' : '15'}`;
      return part === 'quarter' ? `${hour === 1 ? 12 : hour - 1}:45` : whole;
    })
    .replace(/\b(\d{1,2}) ?o['’]? ?clock\b/g, '$1')
    .replace(/(?<![\d:])(\d{1,2}) (?:(?:oh|o) (\d)|([1-5]\d))(?![\d:])/g,
      (_, hour: string, single?: string, double?: string) => `${hour}:${single ? `0${single}` : double}`)
    .replace(/\bin the (morning|afternoon|evening)\b/g, (_, half: string) => (half === 'morning' ? 'am' : 'pm'));
}

function timeAppears(quote: string, time: string): boolean {
  if (!time24.test(time)) return false;
  const [hour, minute] = time.split(':').map(Number);
  for (const [, h, m, pm] of spokenTimes(quote).matchAll(writtenTime)) {
    const sourceHour = Number(h);
    if (Number(m ?? 0) !== minute) continue;
    if (pm) {
      if (sourceHour >= 1 && sourceHour <= 12 && sourceHour % 12 + (pm.toLowerCase() === 'p' ? 12 : 0) === hour) return true;
    } else if (sourceHour === hour || (sourceHour >= 1 && sourceHour <= 12 && sourceHour === (hour % 12 || 12))) {
      return true;
    }
  }
  return false;
}

function timeQuoteEnd(line: string, quote: string, time: string, from: number): number {
  if (!quote.trim()) return -1;
  for (let at = line.indexOf(quote, from); at >= 0; at = line.indexOf(quote, at + 1)) {
    const end = at + quote.length;
    if ((timePart.test(line[at - 1] ?? '') && timePart.test(quote[0]))
      || (timePart.test(line[end] ?? '') && timePart.test(quote[quote.length - 1]))) continue;
    // A quote of only the digits still has to respect an AM or PM written next to it.
    const meridiem = /^\s+(?:[ap]\.?m\.?\b|in the (?:morning|afternoon|evening)\b)/i.exec(line.slice(end));
    if (timeAppears(quote + (meridiem?.[0] ?? ''), time)) return end;
  }
  return -1;
}

function breakAppears(quote: string, minutes: number, hasBreakQuote: boolean): boolean {
  if (/\b(?:half(?:[ -]an?)?|a half)[ -]hour\b/i.test(quote)) return minutes === 30;
  if (/\b(?:a|one)[ -]hour\b/i.test(quote)) return minutes === 60;
  if (/\b(?:a[ -])?quarter(?:[ -]of)?(?:[ -]an?)?[ -]hour\b/i.test(quote)) return minutes === 15;
  for (const [, value, unit] of spokenNumbers(quote).matchAll(/\b(\d+(?:\.\d+)?)[ -]*(minutes?|mins?|hours?|hrs?)\b/gi)) {
    if (Number(value) * (/^h/i.test(unit) ? 60 : 1) === minutes) return true;
  }
  return hasBreakQuote && Array.from(quote.matchAll(/\b(\d+(?:\.\d+)?)m\b/gi))
    .some(([, value]) => Number(value) === minutes);
}

/** A rejected proposal leaves the original line available for the pickers. */
export function checkShiftLine(line: string, answer: ShiftAnswer, today: string, zone: string, deviceAnswer = false) {
  const lower = line.toLowerCase();
  const offsets = deviceAnswer ? relativeDayOffsets(line) : [];
  // The line's own date wins over what the model calls it: it answered "today" for a line that names November 2.
  const written = lineDates(line, today);
  const only = written.length === 1 && written[0]!.length === 1 ? written[0]![0]! : null;
  const dated = (ref: string): string | null => {
    if (only) return only;
    const named = resolveDayRef(ref, today);
    // Two dates, or a number date that reads two ways: kept only when the model names one of them.
    if (written.length) return named && written.some((readings) => readings.includes(named)) ? named : null;
    return ref.toLowerCase() === 'today' || lower.includes(ref.toLowerCase()) ? named : null;
  };
  const shifts: Array<Pick<TimedShift, 'start' | 'end' | 'unpaid_break_min'> & { date: string }> = [];
  let previousEnd = 0;
  for (const [index, item] of answer.shifts.entries()) {
    const { day_ref, start, end, break_min, quotes } = item;
    const firstQuoteEnd = timeQuoteEnd(line, quotes.start, start, previousEnd);
    const endQuoteEnd = firstQuoteEnd < 0 ? -1 : timeQuoteEnd(line, quotes.end, end, firstQuoteEnd);
    if (endQuoteEnd < 0) return null;
    if (!Number.isSafeInteger(break_min) || break_min < 0) return null;
    const next = answer.shifts[index + 1];
    const nextStart = next ? timeQuoteEnd(line, next.quotes.start, next.start, endQuoteEnd) - next.quotes.start.length : line.length;
    const breakRegionEnd = Math.max(endQuoteEnd, nextStart);
    const writtenBreak = readWrittenBreak(line.slice(previousEnd, breakRegionEnd));
    previousEnd = breakRegionEnd;
    if (writtenBreak === null && break_min > 0) {
      const evidence = quotes.break_min ?? line;
      if (!line.includes(evidence) || !breakAppears(evidence, break_min, quotes.break_min !== undefined)) return null;
    }
    const date = dated(day_ref);
    if (!date) return null;
    // Relative words can veto a proposal. They never supply its date.
    if (offsets.length) {
      const current = dateMillis(today);
      const proposed = dateMillis(date);
      if (current === null || proposed === null || !offsets.every((offset) => offset === (proposed - current) / 86_400_000)) return null;
    }
    const first = localStamp(date, start, zone);
    const last = localStamp(end <= start ? addDays(date, 1) : date, end, zone);
    if (!first || !last) return null;
    const shift = { date, start: first, end: last, unpaid_break_min: writtenBreak ?? break_min };
    const minutes = shiftMinutes(shift);
    if (minutes === null || minutes <= 0 || minutes > 16 * 60) return null;
    if (deviceAnswer && shifts.some((other) =>
      Date.parse(first) < Date.parse(other.end) && Date.parse(other.start) < Date.parse(last))) return null;
    shifts.push(shift);
  }
  return shifts;
}

interface CloudLine { line: string; date: string; weekday: string }

export function cloudPreview(line: string, today: string, deviceOnly: DeviceOnlyText): CloudLine | null {
  if (dateMillis(today) === null) return null;
  const { stub_text, schedule_text, stub_picture, schedule_picture } = deviceOnly;
  if (containsDeviceOnly(line, { stub_text, schedule_text, stub_picture, schedule_picture })) return null;
  const clean = removeNames(line, deviceOnly).trim();
  if (!clean || containsDeviceOnly(clean, deviceOnly)) return null;
  return { line: clean, date: today, weekday: days[weekday(today)] };
}

export function cloudBody(line: string, today: string, deviceOnly: DeviceOnlyText, shownAndApproved: CloudLine | null): CloudLine | null {
  const preview = cloudPreview(line, today, deviceOnly);
  return preview && shownAndApproved && preview.line === shownAndApproved.line
    && preview.date === shownAndApproved.date && preview.weekday === shownAndApproved.weekday ? preview : null;
}
