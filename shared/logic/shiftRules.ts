import { addDays, dateMillis, resolveDayRef, weekday, writtenDate } from './dayRef';
import { localStamp, shiftMinutes } from './time';

const days = ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday'];
const weekdayAtStart = new RegExp('^(' + days.join('|') + ')\\b[\\s,:]*');
const time = '\\d{1,2}(?::[0-5]\\d)?(?:\\s*[ap]m)?';
const range = new RegExp('\\b(' + time + ')(?:\\s+(?:to|till|until)\\s+|(?<=\\d)\\s*-\\s*(?=\\d))(' + time + ')(?![\\w:])', 'g');
const duration = '\\d+(?:\\.\\d+)?[ -]*(?:minutes?|mins?|m|hours?|hrs?)|half(?:[ -]an?)?[ -]hour|(?:an?|one)[ -]hour';
const marker = 'unpaid(?:\\s+(?:lunch|break))?|lunch|break';
const beforeMarker = '\\s+(?:for\\s+)?';
const afterMarker = '(?:\\s*:\\s*|\\s+(?:of\\s+)?)';
const breakClause = '\\b(?:a\\s+)?(?:no\\s+(?:unpaid\\s+)?(?:lunch|break)'
  + '|(?:' + duration + ')' + beforeMarker + 'paid\\s+(?:lunch|break)'
  + '|paid\\s+(?:lunch|break)(?:' + afterMarker + '(?:' + duration + '))?'
  + '|(' + duration + ')' + beforeMarker + '(?:' + marker + ')'
  + '|(?:' + marker + ')' + afterMarker + '(' + duration + '))\\b';

function breakMinutes(amount: string | undefined): number | null {
  if (!amount) return 0;
  if (amount.startsWith('half')) return 30;
  const number = /^\d+(?:\.\d+)?/.exec(amount)?.[0];
  if (!number) return 60;
  const minutes = Number(number) * (/^[ -]*h/.test(amount.slice(number.length)) ? 60 : 1);
  return Number.isSafeInteger(minutes) ? minutes : null;
}

function writtenBreaks(line: string) {
  return Array.from(line.toLowerCase().matchAll(new RegExp(breakClause, 'g')));
}

export function readWrittenBreak(line: string): number | null {
  const matches = writtenBreaks(line);
  return matches.length === 1 ? breakMinutes(matches[0][1] ?? matches[0][2]) : null;
}

function clock(text: string) {
  const [, hourText, minuteText, half] = /^(\d{1,2})(?::(\d\d))?(?:\s*([ap])m)?$/.exec(text)!;
  const hour = Number(hourText);
  if (half ? hour < 1 || hour > 12 : hour > 23) return null;
  const minute = Number(minuteText ?? 0);
  return { hour, minutes: (half ? hour % 12 + (half === 'p' ? 12 : 0) : hour) * 60 + minute,
    explicit: Boolean(half) || hour === 0 || hour > 12 || hourText.startsWith('0') };
}

function clockText(minutes: number): string {
  return [Math.floor(minutes / 60), minutes % 60].map((part) => String(part).padStart(2, '0')).join(':');
}

function day(text: string, today: string): string | null {
  if (!text) return today;
  const named = weekdayAtStart.exec(text);
  const rest = named ? text.slice(named[0].length) : text;
  if (!rest) return resolveDayRef(named![1], today);
  const date = rest === 'today' || rest === 'yesterday' ? resolveDayRef(rest, today) : writtenDate(rest, today.slice(0, 4));
  return date && (!named || days[weekday(date)] === named[1]) ? date : null;
}

/** Read a single shift with enough detail to fill the pickers. */
export function readShiftByRules(line: string, today: string, zone: string) {
  if (dateMillis(today) === null) return null;
  const text = line.trim().toLowerCase();
  for (const hit of text.matchAll(range)) {
    const [match, from, to] = hit;
    const before = text.slice(0, hit.index);
    const after = text.slice(hit.index + match.length);
    const prefix = before.trim().replace(/^(?:(?:i\s+)?worked|clocked)\b\s*/, '').replace(/\bfrom\s*$/, '').replace(/[\s,:]+$/, '');
    const breaks = writtenBreaks(after);
    const written = breaks[0];
    if (breaks.length > 1) continue;
    const suffix = (written ? after.slice(0, written.index) : after).replace(/\b(?:with|and)(?:\s+a)?\s*$/, '')
      .replace(/^[\s,:]+|[\s,:.]+$/g, '');
    if (written && !/^[\s.]*$/.test(after.slice(written.index + written[0].length))) continue;
    if (prefix && suffix) continue;
    const date = day(prefix || suffix, today);
    const pause = written ? breakMinutes(written[1] ?? written[2]) : 0;
    const start = clock(from);
    const end = clock(to);
    if (!date || pause === null || !start || !end) continue;

    let finish = end.minutes;
    const afternoon = finish + 720;
    if (!end.explicit && finish < start.minutes && start.hour <= 12 && end.hour <= 11 && afternoon > start.minutes) {
      finish = afternoon;
    }
    if (finish === start.minutes || (finish < start.minutes && !end.explicit)) continue;
    let first: string | null;
    let last: string | null;
    try {
      first = localStamp(date, clockText(start.minutes), zone);
      last = localStamp(finish < start.minutes ? addDays(date, 1) : date, clockText(finish), zone);
    } catch (error) {
      if (error instanceof RangeError) return null;
      throw error;
    }
    if (!first || !last) continue;
    const shift = { date, start: first, end: last, unpaid_break_min: pause };
    const minutes = shiftMinutes(shift);
    if (minutes !== null && minutes > 0 && minutes + pause <= 960) return [shift];
  }
  return null;
}
