import { formatDateRange, formatDay, formatTime, formatTimeRange, formatWeekOf } from '@shared/logic/display';
import { dateMillis } from '@shared/logic/dayRef';
import { t } from '../app/strings';

export const payPeriodLabel = formatDateRange;
export const verdictWeekLabel = formatWeekOf;
export const payrollPeriodSlot = formatDateRange;
export const shiftTimeLabel = formatTimeRange;
export const ruleReadLabel = (date: string) => t('s12.read_date', { date: formatDay(date) });

export function stampLabel(stamp: string) {
  return formatDay(stamp.slice(0, 10)) + ', ' + formatTime(stamp);
}

export function displayWords(text: string) {
  return text.replace(/\b\d{4}-\d{2}-\d{2}\b/g, (date) => dateMillis(date) === null ? date.replaceAll('-', '/') : formatDay(date))
    .replace(/(\p{L})\s*[\u2010-\u2015-]\s*(?=\p{L})/gu, '$1 ');
}
