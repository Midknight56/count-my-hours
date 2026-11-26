export interface ScheduleAnswer {
  days: Array<{ day: string; start: string; end: string }>;
}

const time24 = /^(?:[01]\d|2[0-3]):[0-5]\d$/;

/** These are proposals. Confirm each day on the device before saving a planned shift. */
export function checkSchedule(answer: ScheduleAnswer, device = false) {
  return answer.days.filter(({ day, start, end }) => day.trim() && time24.test(start) && time24.test(end) && start !== end)
    .map(({ day, start, end }) => {
      const span = (minutes(end) - minutes(start) + 1440) % 1440;
      return device && (span < 15 || span > 960) ? { day, start: '', end: '' } : { day, start, end };
    });
}

function minutes(clock: string) {
  return Number(clock.slice(0, 2)) * 60 + Number(clock.slice(3));
}
