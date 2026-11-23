import { useState } from 'preact/hooks';
import { addDays, resolveDayRef } from '@shared/logic/dayRef';
import { formatDay, formatWeekOf } from '@shared/logic/display';
import { payTotals } from '@shared/logic/overtime';
import { periodFor } from '@shared/logic/periods';
import { splitShiftDays } from '@shared/logic/time';
import { HoursScreen, useHours } from '../app/hoursView';
import { todayIso } from '../app/format';
import { go } from '../app/route';
import { Button, t } from '../ui/parts';
import { hours } from '../logic/verdict';
import { shiftTimeLabel } from '../logic/hoursDates';
import { weekdayKeys } from '../logic/addShift';

export function Week() {
  const { workspace, data } = useHours();
  const [offset, setOffset] = useState(0);
  const today = todayIso();
  const weekStart = workspace?.week_start ?? 1;
  const current = resolveDayRef(weekdayKeys[weekStart], today) ?? today;
  const first = addDays(current, offset * 7);
  const last = addDays(first, 6);
  const days = Array.from({ length: 7 }, (_, i) => addDays(first, i));
  const shifts = (data?.records ?? []).map(({ shift }) => shift).filter((shift) => !shift.struck);
  const active = shifts.filter((shift) => splitShiftDays(shift)?.some(({ date }) => date >= first && date <= last));
  const period = workspace && periodFor(today, workspace.period_kind, workspace.period_anchor);
  const logged = (start: string, end: string) => hours(payTotals(shifts, weekStart, { kind: 'none' }, 0, undefined, { start, end }).logged_minutes);

  return <HoursScreen id="S3" title={t('s03.title')}>
    <div class="row-btns">
      <Button kind="main" onClick={() => go('add-shift')}>{t('s03.add_shift')}</Button>
      <Button onClick={() => go('stub-check')}>{t('s03.check_stub')}</Button>
    </div>
    <div class="card stack-s">
      <span>{t('s03.week_hours')}{': '}{logged(current, addDays(current, 6))}{' h'}</span>
      {period && <span>{t('s03.period_hours')}{': '}{logged(period.start, period.end)}{' h'}</span>}
      {period && <span>{t('s03.next_payday')}{': '}{formatDay(period.end)}</span>}
    </div>
    <h2>{formatWeekOf(first)}</h2>
    <ul class="hours-week">
      {days.map((date) => <li class="card" key={date}>
        {t('s03.day_hours', { day: formatDay(date), hours: logged(date, date) })}
      </li>)}
    </ul>
    <div class="row-btns">
      <Button onClick={() => setOffset(offset - 1)}>{t('s03.previous_week')}</Button>
      <Button onClick={() => setOffset(offset + 1)}>{t('s03.next_week')}</Button>
    </div>
    {active.length ? active.map((shift) => <Button key={shift.id} onClick={() => go('shift/' + shift.id)}>
      {formatDay(shift.date)}{': '}{shiftTimeLabel(shift.start, shift.end)}{' '}{shift.planned ? t('s06.planned') : ''}
    </Button>) : <p>{t('s03.empty')}</p>}
    <div class="row-btns">
      <Button onClick={() => go('schedule-photo')}>{t('s03.schedule')}</Button>
      <Button onClick={() => go('pay-stubs')}>{t('s07.title')}</Button>
      <Button onClick={() => go('record')}>{t('s11.title')}</Button>
      <Button onClick={() => go('rules')}>{t('s12.title')}</Button>
    </div>
  </HoursScreen>;
}
