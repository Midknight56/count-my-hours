import { HybridError, type JobHandler } from '@kit';
import { checkRules, type RuleAnswer } from '@shared/logic/ruleCheck';
import { useRef, useState } from 'preact/hooks';
import pack from '@shared/rules/us-federal.json';
import { HoursInput, HoursScreen, hoursRepo, useHours } from '../app/hoursView';
import { app, guarded, useApp } from '../app/core';
import { Button, Field, SourceChip, t } from '../ui/parts';
import { displayWords, ruleReadLabel } from '../logic/hoursDates';
import { queueRules, rulePageInput } from '../logic/rules';
import { useHasCloudUser, waitMessageKey } from '../ui/waitMessage';

const federal = pack[0];

export function Rules() {
  const { workspace, data } = useHours();
  const { jobs, online, account } = useApp();
  const hasUser = useHasCloudUser(account);
  const [opened, setOpened] = useState(false);
  const [text, setText] = useState('');
  const [name, setName] = useState('');
  const [busy, setBusy] = useState(false);
  const [jobId, setJobId] = useState('');
  const [failed, setFailed] = useState(false);
  const fileInput = useRef<HTMLInputElement>(null);
  const job = jobs.find((item) => item.id === jobId) ?? jobs.filter((item) => item.feature === 'f4_rules').at(-1);
  const rule = workspace?.ot_rule;
  const preset = rule?.kind === 'weekly' && rule.threshold_hours === federal.threshold_hours && rule.multiplier === federal.multiplier;

  async function read() {
    if (busy) return;
    setBusy(true);
    setFailed(false);
    try {
      const id = await guarded(() => queueRules(text, name));
      if (id) { setJobId(id); setText(''); }
      else setFailed(true);
    } finally {
      setBusy(false);
    }
  }

  return <HoursScreen id="S12" title={t('s12.title')} back="more" task>
    <div class="card stack">
      <h2>{t('s12.current')}</h2>
      <p>{t(preset ? 's02.preset' : 's02.' + (rule?.kind ?? 'none'))}</p>
      {rule && rule.kind !== 'none' && !preset && <div class="stack-s">
        <span>{t('s02.threshold')}{': '}{rule.threshold_hours}</span>
        <span>{t('s02.multiplier')}{': '}{rule.multiplier}</span>
      </div>}
      {preset && <>
        <p>{displayWords(federal.quote)}</p>
        <a class="btn" href={federal.url}>{t('s12.source')}{': '}{federal.source_name}</a>
        <p>{ruleReadLabel(federal.read_date)}</p>
      </>}
    </div>
    <Button onClick={() => setOpened(!opened)} aria-expanded={opened}>{t('s12.add')}</Button>
    {opened && <form class="stack" onSubmit={(event) => { event.preventDefault(); void read(); }}>
      <HoursInput id="page-source" label={t('s12.source')} value={name} set={setName} required />
      <Field id="official-page" label={t('s12.page')}>
        <textarea id="official-page" class="input" value={text} placeholder={t('s12.paste')} onInput={(event) => setText(event.currentTarget.value)} />
      </Field>
      <input ref={fileInput} type="file" accept="text/plain,.txt" onChange={(event) => {
        const file = event.currentTarget.files?.[0];
        if (file) void file.text().then(setText).catch(() => setFailed(true));
      }} />
      <Button disabled={busy} onClick={() => fileInput.current?.click()}>{t('s12.file')}</Button>
      <Button kind="main" type="submit" disabled={busy || !text.trim() || !name.trim()}>{t('s12.read')}</Button>
    </form>}
    {(failed || job?.status === 'failed' || (job?.status === 'done' && !job.result)) && <p role="status">{t('s12.no_cards')}</p>}
    {job && ['waiting', 'waiting_quota', 'running', 'paused'].includes(job.status) && <>
      {!online && <p>{t('wait.signal')}</p>}
      <p role="status">{t(online ? waitMessageKey(online, hasUser, job.lastError) ?? 's12.waiting_cloud' : 's12.queued')}</p>
    </>}
    {!!data?.cards.length && <>
      <h2>{t('s12.cards')}</h2>
      {data.cards.map((card) => <article class="card stack-s" key={card.id}>
        <h3>{t(`s12.${card.topic}`)}</h3>
        <SourceChip source={card.readSource} />
        <blockquote class="quote">{displayWords(card.quote)}</blockquote>
        <p>{t('s12.source')}{': '}{displayWords(card.source_name)}</p>
      </article>)}
    </>}
  </HoursScreen>;
}

export const readRuleJob: JobHandler = async (job, { payload, modelIndex }) => {
  const owner = app.store;
  // A Send pressed for this page, or a saved yes where the feature may be remembered (this one may not).
  if (!job.approved && !(app.state.consent.text_features.includes(job.feature) && app.hybrid.preview.canRemember(job.feature))) {
    throw new HybridError('declined', 'rule page needs approval');
  }
  const workspace = app.repo.snap().workspace;
  if (!payload || typeof payload !== 'object' || Array.isArray(payload) || !workspace ||
    payload.workspace !== workspace.id || typeof payload.text !== 'string' || typeof payload.source !== 'string') {
    throw new HybridError('bad_request', 'rule page is missing');
  }
  const { text, source } = payload;
  const input = rulePageInput(text);
  const result = await app.hybrid.router.run<RuleAnswer>('f4_rules', input,
    { mode: 'ONLY_IN_CLOUD', consentGiven: true, modelIndex, stepDown: false });
  if (app.store !== owner || app.repo.snap().workspace?.id !== workspace.id) {
    throw new HybridError('bad_request', 'workspace changed');
  }
  const cards = result.value ? checkRules(text, result.value) : [];
  const records = cards.map((card) => ({ ...card, source_name: source }));
  await hoursRepo().putCards(records, records.map((_, index) => job.id + '-' + index),
    result.sourceReported ? result.source : undefined);
  app.telemetry.log('hours_rules_read', { source: 'cloud', cards: Math.min(999, records.length),
    result: records.length ? 'success' : 'blocked' });
  return records.length;
};
