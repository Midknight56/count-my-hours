import { writtenDate } from './dayRef';
import { datedByRange, slashPeriod } from './stubPeriodRange';
import stubNumbers from '../tables/stub_numbers.json';
import { date as readDate } from '@kit';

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
const baseRateLabel = new RegExp(stubNumbers.baseRateLabel, 'i');
const overtimeLabel = new RegExp(stubNumbers.overtimeLabel, 'i');
const regularLabel = new RegExp(stubNumbers.regularLabel, 'i');
const { grossLabel, yearToDate } = stubNumbers;
const labelledGross = new RegExp(
  '(?:(' + yearToDate + ')[ \\t:.-]*)?' + grossLabel + '[ \\t]*(?:\\(?(' + yearToDate + ')\\)?[ \\t]*)?'
    + '(?:(?:came[ \\t]+to|is|was)[ \\t]+|[:=][ \\t]*)?[$€£]?[ \\t]*(' + stubNumbers.number + ')(?![a-z])', 'gi',
);
const trailingYearToDate = new RegExp(
  '^[ \\t]*(?:\\([ \\t]*' + yearToDate + '[ \\t]*\\)|' + yearToDate + '(?![ \\t:.-]*' + grossLabel + '))', 'i',
);
const slashDate = /^(?:\d{1,4}\/\d{1,2}(?:\/\d{1,4})?)$/;
const damagedDecimal = /^[a-z]?\.[a-z0-9]/i;
const decimalComma = /^\d+,\d{2}$/;
const rateWord = /(?<![\p{L}\p{N}_])(?:rate|hourly|per[ \t]+hour|taux|tarifa|rte)(?![\p{L}\p{N}_])|\/hr(?![\p{L}\p{N}_])|@/iu;
const rateWords = new RegExp(rateWord, 'giu');
const quoteParts = new RegExp(
  `\\p{L}:?[ \\t]+(?=(?:[$€£][ \\t]*)?\\d|${month}[ \\t]+\\d)|[ \\t]+|[.*+?^\${}()|[\\]\\\\]`, 'giu',
);

function stubNumber(token: string): number {
  return Number(decimalComma.test(token) ? token.replace(',', '.') : token.replace(/,/g, ''));
}

function conflictingGross(text: string): boolean {
  const amounts = new Set<number>();
  for (const { 0: match, 1: prefix, 2: middle, 3: amount, index } of text.matchAll(labelledGross)) {
    if (prefix || middle || trailingYearToDate.test(text.slice(index + match.length))) continue;
    amounts.add(stubNumber(amount));
    if (amounts.size > 1) return true;
  }
  return false;
}

function quoteFor<T>(field: Quoted<T>, sourceText?: string): string | null {
  if (!field?.quote.trim()) return null;
  const { quote } = field;
  if (sourceText === undefined || sourceText.includes(quote)) return quote;
  // Only a colon joining a label to an amount or date is optional.
  const pattern = quote.replace(quoteParts, (part) => {
    if (/^[ \t]/.test(part)) return '[ \\t]+';
    if (/[ \t]$/.test(part)) return part.replace(/:?[ \t]+$/, '') + ':?[ \\t]+';
    return '\\' + part;
  });
  return new RegExp(pattern, 'iu').exec(sourceText)?.[0] ?? null;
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
  if (!field) return null;
  const { quote } = field;
  const evidence = sourceText ?? quote;
  const read = (text: string) => rangeSide && slashDate.test(text.trim()) ? readDate(text, evidence) : writtenDate(text);
  const date = read(field.value);
  const dates = (words: string) => [...words.matchAll(dateToken)];
  const words = date && wordsFor(quote, sourceText, (text) => dates(text).some(([token]) => read(token) === date),
    (text) => dates(text).length);
  if (date && words) return { value: date, quote: words };
  const ranged = rangeSide && !slashDate.test(field.value.trim()) && datedByRange(evidence, quote, field.value, rangeSide);
  return ranged ? { value: ranged, quote } : null;
}

const numberMatches = (text: string) => text.replace(dateToken, (date) => ' '.repeat(date.length)).matchAll(numberToken);

function numbers(text: string, device: boolean) {
  return [...numberMatches(text)].filter(({ 0: token, index }) => {
    const tail = text.slice(index + token.length);
    return !multiplierSuffix.test(tail) && (!device || !damagedDecimal.test(tail));
  });
}

function premiumRate(text: string, offset: number, length: number) {
  const before = text.slice(0, offset).split(/[\n|;]/).at(-1)!;
  const after = text.slice(offset + length).split(/[\n|;]/)[0]!;
  const earlier = [...numberMatches(before)];
  const previous = earlier.at(-1);
  const label = before.slice(previous ? previous.index + previous[0].length : 0);
  const isPremium = (words: string) => premium.test(words) || overtimeLabel.test(words);
  // A premium label before the next amount belongs to that amount.
  if (isPremium(label) || (!numberMatches(after).next().value && isPremium(after))) return true;
  if (!previous || baseRateLabel.test(label)) return false;
  // An hourly amount can share the label on the hours immediately before it.
  const prior = earlier.at(-2);
  return isPremium(before.slice(prior ? prior.index + prior[0].length : 0, previous.index));
}

function hasRateEvidence(quote: string, source: string, first: number, last: number): boolean {
  if (rateWord.test(quote)) return true;
  for (let start = source.indexOf(quote, first); start >= 0 && start <= last;
    start = source.indexOf(quote, start + 1)) {
    // Keep the extra characters only to check word boundaries at the edges of the window.
    const before = source.slice(Math.max(0, start - 9), start).split(/[\r\n]/).at(-1)!;
    const windowStart = Math.max(0, before.length - 8);
    if (/ at /i.test(before.slice(windowStart))) return true;
    for (const { 0: word, index } of (before + quote[0]).matchAll(rateWords)) {
      if (index >= windowStart && index + word.length <= before.length) return true;
    }
  }
  return false;
}

function checkNumber(field: Quoted<number>, sourceText: string | undefined, max: number, units: 60 | 100, device: boolean, rate = false) {
  const quote = quoteFor(field, sourceText);
  if (!field || !quote || !Number.isFinite(field.value) || field.value < 0 || field.value > max) return null;
  const matches = (token: string) => stubNumber(token) === field.value;
  const holds = (text: string) => numbers(text, device).some(({ 0: token, index }) =>
    matches(token) && (!rate || !(device ? premiumRate(text, index, token.length) : premium.test(text))));
  let words: string | null;
  if (sourceText === undefined) {
    // Typed fields also use this path, with no source text and device off.
    words = holds(quote) && (!rate || !device || rateWord.test(quote)) ? quote : null;
  } else {
    // Check the amount in the source so a cropped quote cannot hide its suffix or label.
    words = null;
    if (holds(quote)) {
      if (numbers(sourceText, device).some(({ 0: token, index: offset }) => {
        if (!matches(token)) return false;
        const earliest = Math.max(0, offset + token.length - quote.length);
        const start = sourceText.indexOf(quote, earliest);
        if (start < 0 || start > offset) return false;
        if (!rate) return true;
        if (!hasRateEvidence(quote, sourceText, start, offset)) return false;
        if (device) return !premiumRate(sourceText, offset, token.length);
        const nextLine = sourceText.indexOf('\n', offset);
        return !premium.test(sourceText.slice(sourceText.lastIndexOf('\n', offset) + 1,
          nextLine < 0 ? sourceText.length : nextLine));
      })) words = quote;
    } else if ((!rate || hasRateEvidence(quote, sourceText, 0, sourceText.length))
      && ![...quote.matchAll(numberToken)].some(([token]) => matches(token))) {
      words = wordsFor(quote, sourceText, holds, (text) => numbers(text, device).length);
    }
  }
  if (!words) return null;
  const whole = Math.round(field.value * units);
  return Number.isSafeInteger(whole) ? { value: whole, quote: words } : null;
}

/** When reading a picture, callers present the source words beside each proposal for confirmation. */
export function checkStub(answer: StubAnswer, sourceText?: string, device = false) {
  const dateWithSourceQuote = (field: Quoted<string>): Quoted<string> => {
    const quote = quoteFor(field, sourceText);
    return field && quote ? { value: field.value, quote } : null;
  };
  const start = dateWithSourceQuote(answer.period_start);
  const end = dateWithSourceQuote(answer.period_end);
  const slash = device ? slashPeriod([start, end], sourceText) : undefined;
  let [periodStart, periodEnd] = slash ?? [
    checkDate(start, sourceText, device ? 'start' : undefined),
    checkDate(end, sourceText, device ? 'end' : undefined),
  ];
  if (periodStart && periodEnd && periodStart.value > periodEnd.value) {
    periodStart = null;
    periodEnd = null;
  }
  const regular = checkNumber(answer.regular_hours, sourceText, 400, 60, device);
  const overtime = checkNumber(answer.overtime_hours, sourceText, 400, 60, device);
  const rate = checkNumber(answer.rate, sourceText, Infinity, 100, device, true);
  const overtimeOnly = (words: string) => overtimeLabel.test(words) && !regularLabel.test(words);
  const regularMinutes = device && regular && overtimeOnly(regular.quote) ? null : regular;
  const gross = device && sourceText !== undefined && conflictingGross(sourceText)
    ? null : checkNumber(answer.gross, sourceText, Infinity, 100, device);
  const rateExceedsGross = rate && regularMinutes && gross
    && BigInt(rate.value) * BigInt(regularMinutes.value) > BigInt(gross.value) * 60n;
  return {
    period_start: periodStart,
    period_end: periodEnd,
    regular_minutes: regularMinutes,
    overtime_minutes: device && overtime && !overtimeLabel.test(overtime.quote) ? null : overtime,
    rate_cents: rateExceedsGross || (device && rate && overtimeLabel.test(rate.quote) && !baseRateLabel.test(rate.quote))
      ? null : rate,
    gross_cents: gross,
  };
}
