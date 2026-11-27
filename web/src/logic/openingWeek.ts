/**
 * The week Week opens on: this week when it holds a shift, else the week of the latest shift up to today. Saved shifts
 * from an earlier week stay in view (a person who logs last week's shifts, or a judge in December with November shifts).
 * A future planned shift never moves it forward.
 */
export function openingWeek(today: string, shiftDates: string[], weekOf: (date: string) => string): string {
  const thisWeek = weekOf(today);
  const past = shiftDates.filter((date) => date <= today).sort();
  if (!past.length || past.some((date) => date >= thisWeek)) return thisWeek;
  return weekOf(past[past.length - 1]!);
}
