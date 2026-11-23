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

function checkDate(field: Quoted<string>, sourceText?: string) {
  const quote = quoteFor(field, sourceText);
  if (!field || !quote) return null;
  const date = writtenDate(field.value);
  if (!date || ![...quote.matchAll(dateToken)].some(([token]) => writtenDate(token) === date)) return null;
  return { value: date, quote };
}

function checkNumber(field: Quoted<number>, sourceText: string | undefined, max: number, units: 60 | 100) {
  const quote = quoteFor(field, sourceText);
  if (!field || !quote || !Number.isFinite(field.value) || field.value < 0 || field.value > max) return null;
  const digits = quote.replace(dateToken, ' ');
  const grounded = [...digits.matchAll(numberToken)].some(([token]) => Number(token.replace(/,/g, '')) === field.value);
  if (!grounded) return null;
  const whole = Math.round(field.value * units);
  return Number.isSafeInteger(whole) ? { value: whole, quote } : null;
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
