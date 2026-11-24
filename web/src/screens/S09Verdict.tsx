import { HoursScreen, useHours } from '../app/hoursView';
import { go } from '../app/route';
import { Button, t } from '../ui/parts';
import { AdaptiveTable } from '../ui/AdaptiveTable';
import { verdictWeekLabel } from '../logic/hoursDates';
import { hours, money, stubVerdict } from '../logic/verdict';

export function Verdict({ id }: { id?: string }) {
  const { workspace, data } = useHours();
  const stub = id ? data?.stubs.find((row) => row.id === id) : data?.stubs[0];
  const view = workspace && stub && stubVerdict(workspace, (data?.records ?? []).map(({ shift }) => shift), stub);
  return <HoursScreen id="S9" title={t('s09.title')} back="pay-stubs">
    {workspace && stub && view && <>
      <p class="card"><strong>{view.line}</strong></p>
      {view.state === 'cannot_tell' && <p>{t('s09.missing')}</p>}
      <h2>{t('s09.weeks')}</h2>
      {/* Tables stack into labelled rows when they do not fit, so words stay whole at 320 px with large text. */}
      <AdaptiveTable label={t('s09.weeks')} columns={[
        { label: t('s09.weeks') }, { label: t('s09.regular') }, { label: t('s12.overtime') },
      ]} rows={view.totals.weeks.map((week) => ({ id: week.start, cells: [
        { value: verdictWeekLabel(week.start) }, { value: hours(week.regular_minutes) }, { value: hours(week.overtime_minutes) },
      ] }))} />
      <AdaptiveTable rows={[
        { id: 'regular', cells: [{ value: t('s09.regular') }, { value: hours(view.totals.regular_minutes) }] },
        { id: 'overtime', cells: [{ value: t('s09.overtime') }, { value: hours(view.overtimeMinutes) }] },
        { id: 'expected', cells: [{ value: t('s09.expected') }, { value: money(view.expected_gross_cents, workspace.currency) }] },
        ...(stub.gross !== null ? [{ id: 'gross', cells: [{ value: t('s09.gross') }, { value: money(Math.round(stub.gross * 100), workspace.currency) }] }] : []),
      ]} />
      <p>{view.roundingLine}</p>
      {(view.state === 'short' || view.state === 'over') &&
        <Button kind="main" onClick={() => go('payroll-note/' + stub.id)}>{t('s09.note')}</Button>}
    </>}
    {data && !stub && <p>{t('s07.empty')}</p>}
  </HoursScreen>;
}
