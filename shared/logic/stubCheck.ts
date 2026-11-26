import { writtenDate } from './dayRef';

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
const numberToken = /(?<![\w.,+-])(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?(?![\w.,]\d|\d)/g;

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

function checkDate(field: Quoted<string>, sourceText?: string) {
  const quote = quoteFor(field, sourceText);
  if (!field || !quote) return null;
  const date = writtenDate(field.value);
  if (!date) return null;
  const dates = (words: string) => [...words.matchAll(dateToken)];
  const words = wordsFor(quote, sourceText, (text) => dates(text).some(([token]) => writtenDate(token) === date),
    (text) => dates(text).length);
  return words ? { value: date, quote: words } : null;
}

function checkNumber(field: Quoted<number>, sourceText: string | undefined, max: number, units: 60 | 100) {
  const quote = quoteFor(field, sourceText);
  if (!field || !quote || !Number.isFinite(field.value) || field.value < 0 || field.value > max) return null;
  const numbers = (text: string) => [...text.replace(dateToken, ' ').matchAll(numberToken)];
  const words = wordsFor(quote, sourceText,
    (text) => numbers(text).some(([token]) => Number(token.replace(/,/g, '')) === field.value),
    (text) => numbers(text).length);
  if (!words) return null;
  const whole = Math.round(field.value * units);
  return Number.isSafeInteger(whole) ? { value: whole, quote: words } : null;
}

/** When reading a picture, callers present the source words beside each proposal for confirmation. */
export function checkStub(answer: StubAnswer, sourceText?: string) {
  let periodStart = checkDate(answer.period_start, sourceText);
  let periodEnd = checkDate(answer.period_end, sourceText);
  if (periodStart && periodEnd && periodStart.value > periodEnd.value) {
    periodStart = null;
    periodEnd = null;
  }
  return {
    period_start: periodStart,
    period_end: periodEnd,
    regular_minutes: checkNumber(answer.regular_hours, sourceText, 400, 60),
    overtime_minutes: checkNumber(answer.overtime_hours, sourceText, 400, 60),
    rate_cents: checkNumber(answer.rate, sourceText, Infinity, 100),
    gross_cents: checkNumber(answer.gross, sourceText, Infinity, 100),
  };
}
