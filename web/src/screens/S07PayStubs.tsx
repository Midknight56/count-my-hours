import { Button, t } from '../ui/parts';
import { Icon, ListCard, ListRow } from '../ui/frame';
import { HoursScreen, useHours } from '../app/hoursView';
import { todayIso } from '../app/format';
import { go } from '../app/route';
import { periodFor } from '@shared/logic/periods';
import { payPeriodLabel } from '../logic/hoursDates';
import { stubVerdict } from '../logic/verdict';

export function PayStubs() {
  const { workspace, data } = useHours();
  const period = workspace && periodFor(todayIso(), workspace.period_kind, workspace.period_anchor);
  const stubs = data?.stubs ?? [];
  const shifts = (data?.records ?? []).map(({ shift }) => shift);
  const open = period && !stubs.some((stub) => stub.period_start === period.start && stub.period_end === period.end);
  return <HoursScreen id="S7" title={t('s07.title')}>
    <Button kind="main" wide onClick={() => go('stub-check')}><Icon name="add" /><span>{t('s07.add')}</span></Button>
    {open && <div class="card stack-s">
      <span>{t('s07.period')}{': '}{payPeriodLabel(period.start, period.end)}</span>
      <span>{t('s07.open')}</span>
    </div>}
    {workspace && stubs.length > 0 && <ListCard>{stubs.map((stub) => {
      const state = stubVerdict(workspace, shifts, stub).state;
      return <ListRow key={stub.id} onClick={() => go('verdict/' + stub.id)}
        name={stub.period_start && stub.period_end ? payPeriodLabel(stub.period_start, stub.period_end) : t('s07.period')}
        value={t(state === 'match' ? 's07.match' : state === 'cannot_tell' ? 's07.open' : 's07.gap')} />;
    })}</ListCard>}
    {!stubs.length && <p>{t('s07.empty')}</p>}
  </HoursScreen>;
}
