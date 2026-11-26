import { formatDateRange, formatDay, formatTime, formatTimeRange, formatWeekOf } from '@shared/logic/display';
import { dateMillis } from '@shared/logic/dayRef';
import { t } from '../app/strings';

export const payPeriodLabel = formatDateRange;
export const verdictWeekLabel = formatWeekOf;
export const payrollPeriodSlot = formatDateRange;
export const shiftTimeLabel = formatTimeRange;
export const ruleReadLabel = (date: string) => t('s12.read_date', { date: formatDay(date) });

/** The device's own date and time for a stored UTC stamp ("...Z"). A stamp with its own offset is already wall time. */
function deviceWall(stamp: string) {
  if (!stamp.endsWith('Z')) return stamp;
  const at = new Date(stamp);
  const two = (value: number) => String(value).padStart(2, '0');
  return `${at.getFullYear()}-${two(at.getMonth() + 1)}-${two(at.getDate())}T${two(at.getHours())}:${two(at.getMinutes())}`;
}

/** When something was entered or changed, as the person's clock read it. */
export function stampLabel(stamp: string) {
  const wall = deviceWall(stamp);
  return formatDay(wall.slice(0, 10)) + ', ' + formatTime(wall);
}

export function displayWords(text: string) {
  return text.replace(/\b\d{4}-\d{2}-\d{2}\b/g, (date) => dateMillis(date) === null ? date.replaceAll('-', '/') : formatDay(date))
    .replace(/(\p{L})\s*[\u2010-\u2015-]\s*(?=\p{L})/gu, '$1 ');
}
