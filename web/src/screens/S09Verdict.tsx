import { HoursScreen, useHours } from '../app/hoursView';
import { go } from '../app/route';
import { Button, t } from '../ui/parts';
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
      <table class="table">
        <thead><tr>
          <th scope="col">{t('s09.weeks')}</th>
          <th scope="col">{t('s09.regular')}</th>
          <th scope="col">{t('s12.overtime')}</th>
        </tr></thead>
        <tbody>{view.totals.weeks.map((week) => <tr key={week.start}>
          <th scope="row">{verdictWeekLabel(week.start)}</th>
          <td>{hours(week.regular_minutes)}</td><td>{hours(week.overtime_minutes)}</td>
        </tr>)}</tbody>
      </table>
      <table class="table"><tbody>
        <tr><th scope="row">{t('s09.regular')}</th><td>{' '}{hours(view.totals.regular_minutes)}</td></tr>
        <tr><th scope="row">{t('s09.overtime')}</th><td>{' '}{hours(view.overtimeMinutes)}</td></tr>
        <tr><th scope="row">{t('s09.expected')}</th><td>{money(view.expected_gross_cents, workspace.currency)}</td></tr>
        {stub.gross !== null && <tr><th scope="row">{t('s09.gross')}</th><td>{money(Math.round(stub.gross * 100), workspace.currency)}</td></tr>}
      </tbody></table>
      <p>{view.roundingLine}</p>
      {(view.state === 'short' || view.state === 'over') &&
        <Button kind="main" onClick={() => go('payroll-note/' + stub.id)}>{t('s09.note')}</Button>}
    </>}
    {data && !stub && <p>{t('s07.empty')}</p>}
  </HoursScreen>;
}
