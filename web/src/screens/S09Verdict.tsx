import { HoursScreen, useHours } from '../app/hoursView';
import { go } from '../app/route';
import { BottomAction, Button, t } from '../ui/parts';
import { Icon, ListCard, ListRow } from '../ui/frame';
import { useFitWord } from '../ui/fit';
import { verdictWeekLabel } from '../logic/hoursDates';
import { hours, money, stubVerdict } from '../logic/verdict';

/** A bar as long as `minutes` is of `most`, so paid and logged can be compared by eye. The words say the numbers. */
function Bar({ minutes, most }: { minutes: number; most: number }) {
  const share = most > 0 ? Math.max(0, Math.min(100, (minutes / most) * 100)) : 0;
  return <span class="vbar" aria-hidden="true"><span style={{ '--share': `${share}%` }} /></span>;
}

export function Verdict({ id }: { id?: string }) {
  const { workspace, data } = useHours();
  // The short amount never splits at large text: its size steps down until the longest word fits the box.
  const fitGap = useFitWord<HTMLSpanElement>();
  const stub = id ? data?.stubs.find((row) => row.id === id) : data?.stubs[0];
  const view = workspace && stub && stubVerdict(workspace, (data?.records ?? []).map(({ shift }) => shift), stub);
  // The line is "Paid 32 h. You logged 35.5 h. $52.50 short.": its sentences, each on its own line, as written.
  const facts = view ? view.line.split(/(?<=\.)\s+/).filter(Boolean) : [];
  const bars = !!view && view.paid_minutes !== null;
  const most = view ? Math.max(view.logged_minutes, view.paid_minutes ?? 0) : 0;
  return <HoursScreen id="S9" title={t('s09.title')} back="pay-stubs" task>
    {workspace && stub && view && <>
      <section class="punch verdict" aria-label={t('s09.title')}>
        {facts.map((fact, index) => {
          const last = index === facts.length - 1;
          if (bars && index < 2) return <div class="verdict-fact" key={index}>
            <p class="verdict-line">{fact}</p>
            <Bar minutes={index === 0 ? view.paid_minutes! : view.logged_minutes} most={most} />
          </div>;
          if (bars && last) return <p class="gap-box" key={index}><Icon name="error" /><span ref={fitGap}>{fact}</span></p>;
          return <p class="verdict-line" key={index}>{fact}</p>;
        })}
      </section>
      {view.state === 'cannot_tell' && <p>{t('s09.missing')}</p>}
      <h2 class="section-title">{t('s09.weeks')}</h2>
      <div class="mono-values"><div class="week-rows"><ListCard label={t('s09.weeks')}>{view.totals.weeks.map((week) => <ListRow key={week.start} name={verdictWeekLabel(week.start)}
        sub={<>{t('s09.regular')} <span class="mono">{hours(week.regular_minutes)}</span> · {t('s12.overtime')} <span class="mono">{hours(week.overtime_minutes)}</span></>} />)}</ListCard></div>
      <div class="pay-rows"><ListCard>
        <ListRow name={t('s09.regular')} value={hours(view.totals.regular_minutes)} />
        <ListRow name={t('s09.overtime')} value={hours(view.overtimeMinutes)} />
        <ListRow name={t('s09.expected')} value={<span class="money">{money(view.expected_gross_cents, workspace.currency)}</span>} />
        {stub.gross !== null && <ListRow name={t('s09.gross')} value={<span class="money">{money(Math.round(stub.gross * 100), workspace.currency)}</span>} />}
      </ListCard></div></div>
      <p>{view.roundingLine}</p>
      {(view.state === 'short' || view.state === 'over') &&
        <BottomAction><Button kind="main" wide onClick={() => go('payroll-note/' + stub.id)}><Icon name="edit_note" /><span>{t('s09.note')}</span></Button></BottomAction>}
    </>}
    {data && !stub && <p>{t('s07.empty')}</p>}
  </HoursScreen>;
}
