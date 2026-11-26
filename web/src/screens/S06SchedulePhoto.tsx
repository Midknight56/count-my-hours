import { useRef, useState } from 'preact/hooks';
import { scheduleDate } from '@shared/logic/dayRef';
import { checkSchedule, usableScheduleDay, type ScheduleAnswer } from '@shared/logic/scheduleCheck';
import { formatDay } from '@shared/logic/display';
import type { Attachment } from '@kit';
import { HoursInput, HoursScreen, hoursRepo, useHours } from '../app/hoursView';
import { app, guarded } from '../app/core';
import { todayIso } from '../app/format';
import { go } from '../app/route';
import { isScheduleExample, prompts } from '../ai/features';
import { Button, SourceChip, t, type ChipSource } from '../ui/parts';
import { ShiftFields, type ShiftDraft } from './S04AddShift';
import { shiftFromFields, zone } from '../logic/addShift';
import { canUsePhoto, photoPart } from '../logic/photos';
import { displayWords, shiftTimeLabel } from '../logic/hoursDates';
import { ReadModelCard, usePhotoGate } from '../ui/modelCard';
import { leftOutRows } from '../logic/leftOutRows';

export function SchedulePhoto() {
  const { workspace, data } = useHours();
  const [name, setName] = useState<string>();
  const [picture, setPicture] = useState<File>();
  const [rows, setRows] = useState<Array<{ id: number; day: string; draft: ShiftDraft }>>([]);
  const [source, setSource] = useState<ChipSource>(null);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [leftOut, setLeftOut] = useState<ReturnType<typeof leftOutRows>>([]);
  const photoInput = useRef<HTMLInputElement>(null);
  const photos = canUsePhoto();
  const photoGate = usePhotoGate(photos);
  const gate = photos ? photoGate : { kind: 'no_api' as const };
  const needsModel = gate && gate.kind !== 'available';
  const writtenName = name ?? workspace?.name_on_schedule ?? '';

  async function read() {
    if (!workspace || !picture || !writtenName.trim() || busy) return;
    setBusy(true);
    setMessage('');
    setRows([]);
    setLeftOut([]);
    setSource(null);
    let input: Attachment | null = null;
    const owner = app.store;
    try {
      if ((await app.hybrid.gate.check(['text', 'image'])).kind === 'available') input = await photoPart(picture);
      if (!input) {
        setMessage('s06.no_model');
        app.telemetry.log('schedule_read', { source: 'none', rows: 0, result: 'blocked' });
        return;
      }
      if (owner !== app.store) return;
      const saved = await guarded(async () => {
        await app.repo.updateWorkspace({ name: workspace.name, name_on_schedule: writtenName.trim() });
        return true;
      });
      if (!saved || owner !== app.store) return;
      const result = await app.hybrid.router.runChecked<ScheduleAnswer>('f2_schedule', {
        prompt: prompts.schedule.replace('{name_on_schedule}', () => writtenName.trim()),
        attachments: [input],
      });
      if (owner !== app.store) return;
      const today = todayIso();
      const checked = result.ok && result.value
        ? checkSchedule(result.value, !result.sourceReported || result.source === 'device') : [];
      const found = isScheduleExample(checked) ? [] : checked.map(({ day, start, end }, id) => ({
        id, day, draft: { date: scheduleDate(day, today) ?? '', start, end, pause: '0' },
      }));
      setRows(found);
      if (result.ok) {
        const omitted = leftOutRows(result.leftOut, 'days');
        if (!result.sourceReported || result.source === 'device') {
          const missing = new Set(omitted.map(({ index }) => index));
          let index = 0;
          for (const row of result.value?.days ?? []) {
            do { index++; } while (missing.has(index));
            if (!usableScheduleDay(row.day)) omitted.push({ index, name: row.day.trim() });
          }
        }
        setLeftOut(omitted.sort((a, b) => a.index - b.index));
      }
      if (result.ok) setSource(result.sourceReported ? result.source : 'unknown');
      if (!found.length) setMessage('s06.missed');
      app.telemetry.log('schedule_read', { source: result.ok ? 'device' : 'none', rows: Math.min(999, found.length),
        result: found.length ? 'success' : 'blocked' });
    } catch {
      setMessage('s06.missed');
      app.telemetry.log('schedule_read', { source: 'none', rows: 0, result: 'failed' });
    } finally {
      setBusy(false);
    }
  }

  async function confirm(id: number, draft: ShiftDraft) {
    if (busy) return;
    const shift = shiftFromFields(draft.date, draft.start, draft.end, Number(draft.pause), zone());
    if (!shift) { setMessage('s04.bad_shift'); return; }
    setBusy(true);
    try {
      const saved = await guarded(() => hoursRepo().addShift({ ...shift, source: 'schedule', planned: true, note: '', struck: false }));
      if (!saved) return;
      setRows((current) => current.filter((row) => row.id !== id));
      setMessage('');
      app.telemetry.log('shift_save', { source: 'schedule' });
      app.telemetry.log('schedule_confirm', { rows: 1 });
    } finally {
      setBusy(false);
    }
  }

  return <HoursScreen id="S6" title={t('s06.title')} back="home" task>
    {photos ? <>
      <HoursInput id="schedule-name" label={t('s06.name')} value={writtenName} set={setName} />
      <input ref={photoInput} type="file" accept="image/jpeg,image/png" capture="environment"
        onChange={(event) => { setPicture(event.currentTarget.files?.[0]); setLeftOut([]); }} />
      <Button disabled={busy} onClick={() => photoInput.current?.click()}>{t('s06.camera')}</Button>
      {picture && <span class="small">{displayWords(picture.name)}</span>}
      <Button kind="main" disabled={busy || !picture || !writtenName.trim()} onClick={() => void read()}>{t('s06.read')}</Button>
    </> : <p>{t('s06.no_model')}</p>}
    <ReadModelCard gate={gate} onType={() => go('add-shift')} />
    {message && !(needsModel && message === 's06.missed') && <p role="status">{t(message)}</p>}
    {leftOut.map(({ index, name }) => <p role="status" key={index}>
      {name ? t('common.left_out_named', { name: displayWords(name) }) : t('common.left_out_row', { row: index })}
    </p>)}
    <SourceChip source={source} />
    {rows.map(({ id, day, draft }) => <form class="card stack" key={id}
      onSubmit={(event) => { event.preventDefault(); void confirm(id, draft); }}>
      {(!draft.start || !draft.end) && <p class="small flush">{t('s06.enter_times', { day: displayWords(day) })}</p>}
      <ShiftFields value={draft} onChange={(next) => setRows((current) =>
        current.map((row) => row.id === id ? { ...row, draft: next } : row))} prefix={'schedule-' + id} screen="s06" />
      {!draft.date && <p class="small flush">{t('common.real_date')}</p>}
      <Button type="submit" disabled={busy}>{t('s06.confirm')}</Button>
    </form>)}
    {(data?.records ?? []).filter(({ shift }) => shift.planned && !shift.struck).map(({ shift }) => <div class="card stack-s" key={shift.id}>
      <strong>{formatDay(shift.date)}{': '}{shiftTimeLabel(shift.start, shift.end)}</strong>
      <span>{t('s06.planned')}</span>
      {shift.end.slice(0, 10) < todayIso() && <Button disabled={busy} onClick={async () => {
        setBusy(true);
        try {
          const saved = await guarded(async () => { await hoursRepo().editShift(shift.id, { planned: false }); return true; });
          app.telemetry.log('shift_change', { action: 'worked_as_planned', result: saved ? 'success' : 'failed' });
        } finally { setBusy(false); }
      }}>{t('s06.worked')}</Button>}
      <Button onClick={() => go('shift/' + shift.id + '?edit=1')}>{t('s06.edit')}</Button>
    </div>)}
    <Button onClick={() => go('add-shift')}>{t('s06.type')}</Button>
  </HoursScreen>;
}
