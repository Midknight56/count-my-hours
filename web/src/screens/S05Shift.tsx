import { useState } from 'preact/hooks';
import type { Shift as ShiftRow } from '@shared/logic/record';
import { formatDay } from '@shared/logic/display';
import { Button, Field, Sheet, t } from '../ui/parts';
import { app, guarded } from '../app/core';
import { HoursScreen, hoursRepo, useHours } from '../app/hoursView';
import { ShiftFields, type ShiftDraft } from './S04AddShift';
import { shiftFromFields, zone } from '../logic/addShift';
import { displayWords, shiftTimeLabel, stampLabel } from '../logic/hoursDates';
import { todayIso } from '../app/format';

export function Shift({ id, edit = false }: { id?: string; edit?: boolean }) {
  const { data } = useHours();
  const record = id ? data?.records.find(({ shift }) => shift.id === id) : data?.records[0];
  const [draft, setDraft] = useState<ShiftDraft | null>(null);
  const [note, setNote] = useState('');
  const [editing, setEditing] = useState(edit);
  const [confirm, setConfirm] = useState(false);
  const [invalid, setInvalid] = useState(false);
  const [busy, setBusy] = useState(false);
  const shift = record?.shift;
  const fields = shift && (draft ?? {
    date: shift.date, start: shift.start.slice(11, 16), end: shift.end.slice(11, 16), pause: String(shift.unpaid_break_min),
  });

  async function change(action: 'edit' | 'delete' | 'worked_as_planned', patch?: Partial<ShiftRow>) {
    if (!shift || busy) return;
    setBusy(true);
    try {
      const repo = hoursRepo();
      const saved = await guarded(async () => {
        if (action === 'delete') await repo.strikeShift(shift.id);
        else await repo.editShift(shift.id, patch ?? { planned: false });
        return true;
      });
      app.telemetry.log('shift_change', { action, result: saved ? 'success' : 'failed' });
      if (saved) { setEditing(false); setConfirm(false); setDraft(null); }
    } finally {
      setBusy(false);
    }
  }

  function save() {
    if (!shift || !fields) return;
    const unchangedTime = fields.date === shift.date && fields.start === shift.start.slice(11, 16)
      && fields.end === shift.end.slice(11, 16) && Number(fields.pause) === shift.unpaid_break_min;
    const values = unchangedTime ? {} : shiftFromFields(fields.date, fields.start, fields.end, Number(fields.pause), zone());
    if (!values) { setInvalid(true); return; }
    void change('edit', { ...values, note: draft ? note : shift.note, planned: shift.planned && Date.parse(shift.end) > Date.now() });
  }

  return <HoursScreen id="S5" title={t('s05.title')} back="home" task>
    {shift && record && <>
      <div class="card stack-s">
        <strong>{formatDay(shift.date)}</strong>
        {shift.struck ? <s>{shiftTimeLabel(shift.start, shift.end)}</s> : <span>{shiftTimeLabel(shift.start, shift.end)}</span>}
        <span>{t('s05.entered')}{': '}{stampLabel(shift.entered_at)}</span>
        <span>{t(shift.struck ? 's05.deleted' : shift.planned ? 's06.planned' : record.revisions.length ? 's05.edited' : 's05.logged')}</span>
        {shift.note && <span>{displayWords(shift.note)}</span>}
      </div>
      {editing && fields ? <form class="stack" onSubmit={(event) => { event.preventDefault(); save(); }}>
        <ShiftFields prefix="edit-shift" screen="s05" value={fields} onChange={(value) => {
          if (!draft) setNote(shift.note);
          setDraft(value);
        }} />
        <Field id="shift-note" label={t('s05.note')}>
          <textarea id="shift-note" class="input" value={draft ? note : shift.note} onInput={(event) => {
            setDraft(fields); setNote(event.currentTarget.value);
          }} />
        </Field>
        {invalid && <p class="err" role="alert">{t('s04.bad_shift')}</p>}
        <div class="row-btns">
          <Button type="submit" kind="main" disabled={busy}>{t('s05.save')}</Button>
          <Button onClick={() => { setEditing(false); setDraft(null); setInvalid(false); }}>{t('common.cancel')}</Button>
        </div>
      </form> : !shift.struck && <div class="row-btns">
        {shift.planned && shift.end.slice(0, 10) < todayIso() &&
          <Button onClick={() => void change('worked_as_planned')} disabled={busy}>{t('s06.worked')}</Button>}
        <Button onClick={() => { setEditing(true); setInvalid(false); }}>{t('s05.edit')}</Button>
        <Button kind="danger" onClick={() => setConfirm(true)}>{t('s05.delete')}</Button>
      </div>}
      <h2>{t('s05.history')}</h2>
      {record.revisions.length ? record.revisions.map((row) => <div class="card" key={row.id}>
        {stampLabel(row.at)}{' '}{t(row.field === 'struck' ? 's05.deleted' : 's05.edited')}
      </div>) : <p>{t('s05.no_history')}</p>}
      {confirm && <Sheet title={t('s05.delete_prompt')} onClose={() => setConfirm(false)}>
        <div class="row-btns">
          <Button onClick={() => setConfirm(false)}>{t('s05.keep')}</Button>
          <Button kind="danger" disabled={busy} onClick={() => void change('delete')}>{t('s05.delete')}</Button>
        </div>
      </Sheet>}
    </>}
  </HoursScreen>;
}
