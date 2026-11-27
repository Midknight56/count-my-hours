import { useState } from 'preact/hooks';
import { addDays, resolveDayRef, weekday } from '@shared/logic/dayRef';
import { formatDay, formatWeekOf } from '@shared/logic/display';
import { payTotals } from '@shared/logic/overtime';
import { periodFor } from '@shared/logic/periods';
import { splitShiftDays } from '@shared/logic/time';
import { HoursScreen, useHours } from '../app/hoursView';
import { todayIso } from '../app/format';
import { go } from '../app/route';
import { Button, t } from '../ui/parts';
import { Icon, ListCard, ListRow } from '../ui/frame';
import { hours, stubVerdict } from '../logic/verdict';
import { shiftTimeLabel } from '../logic/hoursDates';
import { weekdayKeys } from '../logic/addShift';
import { openingWeek } from '../logic/openingWeek';

/**
 * Week: the punch card. One card holds the week line, seven holes (a worked day is punched, a day in a short paid
 * period is a dashed coral ring, so shape and colour both say it), the week's hours in the mono face, a tear line,
 * then the pay period and payday. Then Add a shift, the two other starts, and the week's shifts as one list.
 */
export function Week() {
  const { workspace, data } = useHours();
  const [offset, setOffset] = useState(0);
  const today = todayIso();
  const weekStart = workspace?.week_start ?? 1;
  const records = data?.records ?? [];
  const shifts = records.map(({ shift }) => shift).filter((shift) => !shift.struck);
  const weekOf = (date: string) => resolveDayRef(weekdayKeys[weekStart], date) ?? date;
  const current = openingWeek(today, shifts.flatMap((shift) => splitShiftDays(shift)?.map(({ date }) => date) ?? []), weekOf);
  const first = addDays(current, offset * 7);
  const last = addDays(first, 6);
  const days = Array.from({ length: 7 }, (_, i) => addDays(first, i));
  // The week's shifts, the oldest first, as on the iPhone and the board.
  const active = shifts.filter((shift) => splitShiftDays(shift)?.some(({ date }) => date >= first && date <= last))
    .sort((a, b) => a.date.localeCompare(b.date) || a.start.localeCompare(b.start));
  // The pay period of the week shown, as the hours on the card are the week shown.
  const period = workspace && periodFor(first, workspace.period_kind, workspace.period_anchor);
  const logged = (start: string, end: string) => hours(payTotals(shifts, weekStart, { kind: 'none' }, 0, undefined, { start, end }).logged_minutes);

  // A day is punched when worked minutes were logged on it (a planned shift is not worked yet).
  const worked = (date: string) => shifts.some((shift) => !shift.planned && splitShiftDays(shift)?.some((day) => day.date === date && day.minutes > 0));
  // A stub in this week that came out short: its last worked day in the week shows the dashed ring.
  const short = !!workspace && (data?.stubs ?? []).some((stub) => stub.period_start && stub.period_end && stub.period_start <= last
    && stub.period_end >= first && stubVerdict(workspace, records.map(({ shift }) => shift), stub).state === 'short');
  const lastWorked = [...days].reverse().find(worked);
  // The hours on the card are the hours of the week shown (the week you browse to), as on the iPhone and the board.
  const weekHours = logged(first, last);

  return <HoursScreen id="S3" title={t('s03.title')}>
    <section class="punch" aria-label={formatWeekOf(first)}>
      <div class="punch-nav">
        <button class="punch-step" aria-label={t('s03.previous_week')} onClick={() => setOffset(offset - 1)}><Icon name="chevron_left" /></button>
        <h2 class="punch-week">{formatWeekOf(first)}</h2>
        <button class="punch-step" aria-label={t('s03.next_week')} onClick={() => setOffset(offset + 1)}><Icon name="chevron_right" /></button>
      </div>
      <ul class="punch-days">
        {days.map((date) => {
          const dayName = t(`s02.${weekdayKeys[weekday(date)]}`);
          const kind = short && date === lastWorked ? 'short' : worked(date) ? 'worked' : 'open';
          return <li key={date} class="punch-day" aria-label={t('s03.day_hours', { day: formatDay(date), hours: logged(date, date) })}>
            <span class="punch-dow" aria-hidden="true">{dayName.slice(0, 2)}</span>
            <span class={`hole ${kind}`} data-hole={kind} aria-hidden="true" />
          </li>;
        })}
      </ul>
      <div class="punch-hero" style={{ '--n': String(weekHours.length) }}>
        <span class="punch-label">{t('s03.week_hours')}</span>
        <span class="punch-hours"><span class="mono punch-big">{weekHours}</span><span class="punch-unit">{' h'}</span></span>
      </div>
      <hr class="tear" />
      {period && <div class="punch-line"><span>{t('s03.period_hours')}</span><span class="mono">{logged(period.start, period.end)}{' h'}</span></div>}
      {period && <div class="punch-line"><span>{t('s03.next_payday')}</span><span class="mono">{formatDay(addDays(period.end, 1))}</span></div>}
    </section>
    <Button kind="main" wide onClick={() => go('add-shift')}><Icon name="add" /><span>{t('s03.add_shift')}</span></Button>
    <div class="btn-pair">
      <Button onClick={() => go('schedule-photo')}>{t('s03.schedule')}</Button>
      <Button onClick={() => go('stub-check')}>{t('s03.check_stub')}</Button>
    </div>
    {active.length ? <ListCard>{active.map((shift) => <ListRow key={shift.id} onClick={() => go('shift/' + shift.id)}
      name={formatDay(shift.date)} sub={<><span class="mono row-figure">{shiftTimeLabel(shift.start, shift.end)}</span>{shift.planned ? ` ${t('s06.planned')}` : ''}</>} />)}</ListCard>
      : <p>{t('s03.empty')}</p>}
  </HoursScreen>;
}
