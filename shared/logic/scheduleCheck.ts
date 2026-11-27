export interface ScheduleAnswer {
  days: Array<{ day: string; start: string; end: string }>;
}

const time24 = /^(?:[01]\d|2[0-3]):[0-5]\d$/;

/** These are proposals. Confirm each day on the device before saving a planned shift. */
export function checkSchedule(answer: ScheduleAnswer, device = false) {
  const rows = answer.days.filter(({ day, start, end }) =>
    day.trim() && time24.test(start) && time24.test(end) && start !== end);
  if (!device) return rows.map(({ day, start, end }) => ({ day, start, end }));

  const dayKey = (day: string) => day.trim().toLowerCase().replace(/\s+/g, ' ');
  const previousEnds = new Map<string, number>();
  const conflicting = new Set<string>();
  for (const { day, start, end } of rows) {
    const key = dayKey(day);
    const first = minutes(start);
    if (first < (previousEnds.get(key) ?? 0)) conflicting.add(key);
    previousEnds.set(key, first + duration(start, end));
  }
  return rows.map(({ day, start, end }) => {
    const span = duration(start, end);
    return conflicting.has(dayKey(day)) || span < 15 || span > 960
      ? { day, start: '', end: '' } : { day, start, end };
  });
}

function duration(start: string, end: string) {
  return (minutes(end) - minutes(start) + 1440) % 1440;
}

function minutes(clock: string) {
  return Number(clock.slice(0, 2)) * 60 + Number(clock.slice(3));
}
