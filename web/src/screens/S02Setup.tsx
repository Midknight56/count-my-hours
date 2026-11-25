import { useState } from 'preact/hooks';
import pack from '@shared/rules/us-federal.json';
import domain from '@shared/schemas/domain_enums.json';
import type { OvertimeRule } from '@shared/logic/overtime';
import type { PeriodKind } from '@shared/logic/periods';
import type { RoundingMinutes } from '@shared/logic/time';
import { dateMillis } from '@shared/logic/dayRef';
import { app } from '../app/core';
import { act } from '../app/act';
import { go } from '../app/route';
import { todayIso } from '../app/format';
import { HoursInput, HoursScreen } from '../app/hoursView';
import { WorkspaceExistsError } from '../data/repo';
import { Button, Field, t, Select } from '../ui/parts';
import { nameHint } from '../app/strings';
import { weekdayKeys } from '../logic/addShift';
import { displayWords } from '../logic/hoursDates';

const federal = pack[0];
const preset: OvertimeRule = { kind: 'weekly', threshold_hours: federal.threshold_hours, multiplier: federal.multiplier };

export function Setup() {
  const [name, setName] = useState('');
  const [rate, setRate] = useState('');
  const [currency, setCurrency] = useState('USD');
  const [period, setPeriod] = useState<PeriodKind>('weekly');
  const [anchor, setAnchor] = useState(todayIso);
  const [week, setWeek] = useState(1);
  const [rule, setRule] = useState<'preset' | 'custom'>('preset');
  const [kind, setKind] = useState<OvertimeRule['kind']>('weekly');
  const [threshold, setThreshold] = useState(String(federal.threshold_hours));
  const [multiplier, setMultiplier] = useState(String(federal.multiplier));
  const [rounding, setRounding] = useState<RoundingMinutes>(0);
  const [own, setOwn] = useState('');
  const [employer, setEmployer] = useState('');
  const [invalid, setInvalid] = useState(false);
  const [busy, setBusy] = useState(false);

  async function start() {
    if (busy || !name.trim()) return;
    const overtime: OvertimeRule = rule === 'preset' ? preset : kind === 'none' ? { kind }
      : { kind, threshold_hours: Number(threshold), multiplier: Number(multiplier) };
    const customValid = rule === 'preset' || overtime.kind === 'none' || (threshold !== '' && multiplier !== '' &&
      Number.isSafeInteger(Math.round(overtime.threshold_hours * 60)) && overtime.threshold_hours >= 0 &&
      Number.isFinite(overtime.multiplier) && overtime.multiplier >= 1);
    if (!rate || !Number.isSafeInteger(Math.round(Number(rate) * 100)) || Number(rate) < 0 || !customValid || dateMillis(anchor) === null) {
      setInvalid(true);
      return;
    }
    setBusy(true);
    setInvalid(false);
    try {
      const saved = await act('workspace_create', {}, async () => {
        try {
          await app.repo.createWorkspace({
            name, rate: Number(rate), currency, period_kind: period, period_anchor: anchor, week_start: week,
            ot_rule: overtime, rounding_min: rounding, own_name: own.trim(), employer_name: employer.trim(),
          });
          return true;
        } catch (error) {
          if (!(error instanceof WorkspaceExistsError)) throw error;
          await app.repo.load();
          return false;
        }
      }, (created) => created ? 'success' : 'blocked');
      if (saved === undefined) return;
      if (saved) {
        app.telemetry.log('workspace_create');
        app.telemetry.log('hours_setup', { period_kind: period, rule_kind: overtime.kind });
        app.telemetry.log('hours_rule_change', { kind: overtime.kind });
      }
      go('home', true);
    } finally {
      setBusy(false);
    }
  }

  return <HoursScreen id="S2" title={t('s02.title')}>
    <form class="stack" onSubmit={(event) => { event.preventDefault(); void start(); }}>
      <Field id="workspace-name" label={t('setup.name')}>
        <input id="workspace-name" class="input" value={name} placeholder={nameHint()} maxLength={60} required
          onInput={(event) => setName(event.currentTarget.value)} />
      </Field>
      <HoursInput id="pay-rate" label={t('s02.rate')} value={rate} set={setRate} type="number" min="0" step="0.01" required />
      <Field id="pay-currency" label={t('s02.currency')}>
        <Select id="pay-currency" value={currency} onChange={(event) => setCurrency(event.currentTarget.value)}>
          {Intl.supportedValuesOf('currency').map((code) => <option key={code}>{code}</option>)}
        </Select>
      </Field>
      <Field id="pay-period" label={t('s02.period')}>
        <Select id="pay-period" value={period} onChange={(event) => setPeriod(event.currentTarget.value as PeriodKind)}>
          {domain.$defs.period_kind.enum.map((kind) => <option key={kind} value={kind}>{t(`s02.period_${kind}`)}</option>)}
        </Select>
      </Field>
      <HoursInput id="pay-anchor" label={t('s02.anchor')} value={anchor} set={setAnchor} type="date" required />
      <Field id="week-start" label={t('s02.week_start')}>
        <Select id="week-start" value={week} onChange={(event) => setWeek(Number(event.currentTarget.value))}>
          {weekdayKeys.map((day, value) => <option key={day} value={value}>{t(`s02.${day}`)}</option>)}
        </Select>
      </Field>
      <Field id="work-rule" label={t('s02.overtime')}>
        <Select id="work-rule" value={rule} onChange={(event) => setRule(event.currentTarget.value as typeof rule)}>
          <option value="preset">{t('s02.preset')}</option>
          <option value="custom">{t('s02.custom')}</option>
        </Select>
      </Field>
      {rule === 'preset' ? <div class="card stack-s">
        <span>{displayWords(federal.quote)}</span>
        <a class="btn" href={federal.url}>{t('s02.source')}{': '}{federal.source_name}</a>
      </div> : <>
        <Field id="rule-kind" label={t('s02.custom')}>
          <Select id="rule-kind" value={kind} onChange={(event) => setKind(event.currentTarget.value as typeof kind)}>
            {(['none', 'weekly', 'daily'] as const).map((option) =>
              <option key={option} value={option}>{t(`s02.${option}`)}</option>)}
          </Select>
        </Field>
        {kind !== 'none' && <>
          <HoursInput id="rule-threshold" label={t('s02.threshold')} value={threshold} set={setThreshold} type="number" min="0" step="any" required />
          <HoursInput id="rule-multiplier" label={t('s02.multiplier')} value={multiplier} set={setMultiplier} type="number" min="1" step="any" required />
        </>}
      </>}
      <Field id="work-rounding" label={t('s02.rounding')}>
        <Select id="work-rounding" value={rounding} onChange={(event) => setRounding(Number(event.currentTarget.value) as RoundingMinutes)}>
          {domain.$defs.rounding_min.enum.map((minutes) => <option key={minutes} value={minutes}>
            {minutes ? t('s02.rounding_minutes', { minutes }) : t('s02.rounding_off')}
          </option>)}
        </Select>
      </Field>
      <HoursInput id="own-name" label={t('s02.own_name')} value={own} set={setOwn} />
      <HoursInput id="employer-name" label={t('s02.employer_name')} value={employer} set={setEmployer} />
      {invalid && <p class="err" role="alert">{t('s02.invalid')}</p>}
      <Button type="submit" kind="main" disabled={busy || !name.trim()} aria-describedby={name.trim() ? undefined : 'start-reason'}>{t('s02.start')}</Button>
      {!name.trim() && <p id="start-reason" class="small">{t('setup.name_required')}</p>}
    </form>
  </HoursScreen>;
}
