import { writtenDate } from './dayRef';
import { datedByRange } from './stubPeriodRange';
import stubNumbers from '../tables/stub_numbers.json';

type Quoted<T> = { value: T; quote: string } | null;

export interface StubAnswer {
  period_start: Quoted<string>;
  period_end: Quoted<string>;
  regular_hours: Quoted<number>;
  overtime_hours: Quoted<number>;
  rate: Quoted<number>;
  gross: Quoted<number>;
}

const month = '(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\\.?';
const day = '\\d{1,2}(?:st|nd|rd|th)?';
const dateToken = new RegExp(
  `\\b(?:\\d{4}[-/]\\d{1,2}[-/]\\d{1,2}|\\d{1,2}[-/]\\d{1,2}[-/]\\d{4}|${month}\\s+${day},?\\s+\\d{4}|${day}\\s+${month},?\\s+\\d{4})\\b`, 'gi',
);
const numberToken = new RegExp(stubNumbers.number, 'g');
const multiplierSuffix = new RegExp(stubNumbers.multiplierSuffix, 'i');
const premium = new RegExp(stubNumbers.premium, 'i');

function quoteFor<T>(field: Quoted<T>, sourceText?: string): string | null {
  if (!field?.quote.trim()) return null;
  return sourceText === undefined || sourceText.includes(field.quote) ? field.quote : null;
}

/**
 * The words used for a value: the quote when it holds the value. A model may quote only the label ("Regular"); in
 * pasted text the value must then be the only one of its kind on the one line that holds the label, and that line is
 * shown. A photo has no text to look along.
 */
function wordsFor(quote: string, sourceText: string | undefined, holds: (words: string) => boolean,
  count: (words: string) => number): string | null {
  if (holds(quote)) return quote;
  const lines = sourceText?.split(/\r?\n/).filter((line) => line.includes(quote)) ?? [];
  const line = lines.length === 1 ? lines[0]!.trim() : '';
  return line && count(line) === 1 && holds(line) ? line : null;
}

function checkDate(field: Quoted<string>, sourceText: string | undefined, rangeSide?: 'start' | 'end') {
  const quote = quoteFor(field, sourceText);
  if (!field || !quote) return null;
  const date = writtenDate(field.value);
  const dates = (words: string) => [...words.matchAll(dateToken)];
  const words = date && wordsFor(quote, sourceText, (text) => dates(text).some(([token]) => writtenDate(token) === date),
    (text) => dates(text).length);
  if (date && words) return { value: date, quote: words };
  const ranged = rangeSide && datedByRange(sourceText ?? quote, quote, field.value, rangeSide);
  return ranged ? { value: ranged, quote } : null;
}

function numbers(text: string) {
  const withoutDates = text.replace(dateToken, (date) => ' '.repeat(date.length));
  return [...withoutDates.matchAll(numberToken)].filter(({ 0: token, index }) =>
    !multiplierSuffix.test(text.slice(index + token.length)));
}

function checkNumber(field: Quoted<number>, sourceText: string | undefined, max: number, units: 60 | 100, rate = false) {
  const quote = quoteFor(field, sourceText);
  if (!field || !quote || !Number.isFinite(field.value) || field.value < 0 || field.value > max) return null;
  const matches = (token: string) => Number(token.replace(/,/g, '')) === field.value;
  const holds = (text: string) => (!rate || !premium.test(text)) && numbers(text).some(([token]) => matches(token));
  let words: string | null;
  if (sourceText === undefined) {
    words = holds(quote) ? quote : null;
  } else {
    // Check the whole pasted line so a cropped quote cannot hide a suffix or a premium label.
    words = null;
    if (holds(quote)) {
      if (numbers(sourceText).some(({ 0: token, index: offset }) => {
        if (!matches(token)) return false;
        const earliest = Math.max(0, offset + token.length - quote.length);
        const start = sourceText.indexOf(quote, earliest);
        if (start < 0 || start > offset) return false;
        if (!rate) return true;
        const nextLine = sourceText.indexOf('\n', offset);
        return !premium.test(sourceText.slice(sourceText.lastIndexOf('\n', offset) + 1,
          nextLine < 0 ? sourceText.length : nextLine));
      })) words = quote;
    } else if (![...quote.matchAll(numberToken)].some(([token]) => matches(token))) {
      words = wordsFor(quote, sourceText, holds, (text) => numbers(text).length);
    }
  }
  if (!words) return null;
  const whole = Math.round(field.value * units);
  return Number.isSafeInteger(whole) ? { value: whole, quote: words } : null;
}

/** When reading a picture, callers present the source words beside each proposal for confirmation. */
export function checkStub(answer: StubAnswer, sourceText?: string, device = false) {
  let periodStart = checkDate(answer.period_start, sourceText, device ? 'start' : undefined);
  let periodEnd = checkDate(answer.period_end, sourceText, device ? 'end' : undefined);
  if (periodStart && periodEnd && periodStart.value > periodEnd.value) {
    periodStart = null;
    periodEnd = null;
  }
  return {
    period_start: periodStart,
    period_end: periodEnd,
    regular_minutes: checkNumber(answer.regular_hours, sourceText, 400, 60),
    overtime_minutes: checkNumber(answer.overtime_hours, sourceText, 400, 60),
    rate_cents: checkNumber(answer.rate, sourceText, Infinity, 100, true),
    gross_cents: checkNumber(answer.gross, sourceText, Infinity, 100),
  };
}
