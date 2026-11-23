export interface ScheduleAnswer {
  days: Array<{ day: string; start: string; end: string }>;
}

const time24 = /^(?:[01]\d|2[0-3]):[0-5]\d$/;

/** These are proposals. Confirm each day on the device before saving a planned shift. */
export function checkSchedule(answer: ScheduleAnswer) {
  return answer.days.filter(({ day, start, end }) => day.trim() && time24.test(start) && time24.test(end) && start !== end)
    .map(({ day, start, end }) => ({ day, start, end }));
}
