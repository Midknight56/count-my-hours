import clock from '../tables/schedule_clock.json';

export interface ScheduleAnswer {
  days: Array<{ day: string; start: string; end: string; start_written?: string; end_written?: string }>;
}

export const usableScheduleDay = (day: string) => !!day.trim() && !/^<[^>]+>$/.test(day.trim());

const time24 = /^(?:[01]\d|2[0-3]):[0-5]\d$/;
const marked = new RegExp(clock.marked, 'i');
const colon = new RegExp(clock.colon);
const compact = new RegExp(clock.compact);

function copiedTime(text: string) {
  const time = text.trim();
  const withPeriod = marked.exec(time);
  if (withPeriod) {
    const hour = Number(withPeriod[1]) % 12 + (withPeriod[3]!.toLowerCase() === 'p' ? 12 : 0);
    return { time: String(hour).padStart(2, '0') + ':' + (withPeriod[2] ?? '00'), style: 'marked' };
  }
  const packed = compact.exec(time);
  if (packed) return { time: packed[1]! + ':' + packed[2]!, style: 'clock24' };
  const split = colon.exec(time);
  if (!split) return null;
  const hour = split[1]!;
  // A leading zero, midnight or an hour after noon signals a 24-hour clock.
  const style = hour.startsWith('0') && hour.length === 2 || Number(hour) === 0 || Number(hour) > 12
    ? 'clock24' : 'unmarked';
  return { time: hour.padStart(2, '0') + ':' + split[2]!, style };
}

function minutes(time: string): number {
  return Number(time.slice(0, 2)) * 60 + Number(time.slice(3));
}

function checkedTime(copied: ReturnType<typeof copiedTime>, proposed: string): string {
  if (!copied) return '';
  if (copied.style !== 'unmarked') return copied.time;
  return time24.test(proposed) && minutes(copied.time) % 720 === minutes(proposed) % 720 ? proposed : '';
}

function copiedRow({ day, start, end, start_written, end_written }: ScheduleAnswer['days'][number]) {
  if (start_written !== undefined || end_written !== undefined) {
    const a = copiedTime(start_written ?? '');
    const b = copiedTime(end_written ?? '');
    if (start_written === undefined || end_written === undefined) {
      return { day, start: checkedTime(a, ''), end: checkedTime(b, '') };
    }
    const from = checkedTime(a, start);
    const to = checkedTime(b, end);
    if (!from || !to || from === to) return { day, start: '', end: '' };
    const duration = (minutes(to) - minutes(from) + 1440) % 1440;
    const inferred = a?.style === 'unmarked' || b?.style === 'unmarked';
    if (inferred && (duration < 15 || duration > 960)) return { day, start: '', end: '' };
    return { day, start: from, end: to };
  }
  // Older answers put the written times directly in start and end.
  const a = copiedTime(start);
  const b = copiedTime(end);
  const from = checkedTime(a, '');
  const to = checkedTime(b, '');
  return from && from === to ? { day, start: '', end: '' } : { day, start: from, end: to };
}

/** These are proposals. Confirm each day on the device before saving a planned shift. */
export function checkSchedule(answer: ScheduleAnswer, copied = false) {
  if (copied) return answer.days.filter(({ day }) => usableScheduleDay(day)).map(copiedRow);
  return answer.days.filter(({ day, start, end }) => day.trim() && time24.test(start) && time24.test(end) && start !== end)
    .map(({ day, start, end }) => ({ day, start, end }));
}
