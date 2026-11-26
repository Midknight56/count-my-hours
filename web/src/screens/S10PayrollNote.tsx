import { useEffect, useLayoutEffect, useRef, useState } from 'preact/hooks';
import { builtinNote, type Note } from '@shared/logic/slots';
import { app, cloudOpen, guarded, toast } from '../app/core';
import { HoursInput, HoursScreen, useHours } from '../app/hoursView';
import { BottomAction, Button, Field, SourceChip, t, type ChipSource } from '../ui/parts';
import { Icon } from '../ui/frame';
import { isNoteSent, markNoteSent, noteActions, writeNote } from '../logic/payrollNote';
import { payrollPeriodSlot, displayWords } from '../logic/hoursDates';
import { hours, money, stubVerdict } from '../logic/verdict';
import { ReadModelCard } from '../ui/modelCard';

export function PayrollNote({ id }: { id?: string }) {
  const { workspace, data, gate, online } = useHours();
  const needsModel = gate.kind !== 'available' && !(online && cloudOpen());
  const owner = app.store;
  const stub = id ? data?.stubs.find((row) => row.id === id) : data?.stubs[0];
  const view = workspace && stub && stubVerdict(workspace, (data?.records ?? []).map(({ shift }) => shift), stub);
  const [draft, setDraft] = useState<Note>();
  const [edited, setEdited] = useState<Note>();
  const [editing, setEditing] = useState(false);
  const [own, setOwn] = useState<string>();
  const [employer, setEmployer] = useState<string>();
  const [sent, setSent] = useState(false);
  const [busy, setBusy] = useState(false);
  const [source, setSource] = useState<ChipSource>(null);
  const [deviceTimedOut, setDeviceTimedOut] = useState(false);
  const [manual, setManual] = useState(false);
  // The note box is as tall as the note, so all of it shows (a browser with no field-sizing grows it here).
  const bodyBox = useRef<HTMLTextAreaElement>(null);

  useEffect(() => {
    let current = true;
    setSent(false);
    if (stub) void isNoteSent(owner, stub.id).then((value) => { if (current) setSent(value); });
    return () => { current = false; };
  }, [owner, stub?.id]);

  const name = own ?? workspace?.own_name ?? '';
  const employerName = employer ?? workspace?.employer_name ?? '';
  const kind = view?.state === 'short' || view?.state === 'over' ? view.state : null;
  const filled = draft && workspace && stub && view && noteActions(draft, {
    NAME: displayWords(name), EMPLOYER: displayWords(employerName),
    PERIOD: stub.period_start && stub.period_end ? payrollPeriodSlot(stub.period_start, stub.period_end) : undefined,
    HOURS_LOGGED: hours(view.logged_minutes) + ' h',
    HOURS_PAID: view.paid_minutes === null ? undefined : hours(view.paid_minutes) + ' h',
    GAP_HOURS: view.gap_minutes === null ? undefined : hours(Math.abs(view.gap_minutes)) + ' h',
    GAP_MONEY: view.gap_money_cents === null ? undefined : money(Math.abs(view.gap_money_cents), workspace.currency),
  });
  const note = edited ?? (filled ? filled.note : null);
  const noteBody = note?.body;
  useLayoutEffect(() => {
    const box = bodyBox.current;
    if (!box) return;
    const grow = () => {
      box.style.removeProperty('--grow');
      box.style.setProperty('--grow', `${box.scrollHeight + box.offsetHeight - box.clientHeight}px`);
    };
    grow();
    window.addEventListener('resize', grow);
    return () => window.removeEventListener('resize', grow);
  }, [noteBody, !!draft]);
  const ready = (filled?.canCopy || ((deviceTimedOut || manual) && edited)) && note && note.subject.trim() && note.body.trim() &&
    !/[{}]/.test(note.subject + note.body);

  function typeNote() {
    if (busy) return;
    setManual(true);
    setDraft(builtinNote());
    setEdited({ subject: '', body: '' });
    setSource(null);
    setDeviceTimedOut(false);
    setEditing(true);
  }

  async function write() {
    if (!kind || busy) return;
    setBusy(true);
    setDeviceTimedOut(false);
    try {
      const result = await writeNote(kind, (side, timedOut) => {
        if (owner !== app.store) return;
        setSource(side === 'builtin' ? null : side);
        setDeviceTimedOut(timedOut);
        app.telemetry.log('payroll_note_write', { source: side === 'unknown' ? 'none' : side, result: 'success' });
      });
      if (owner !== app.store) return;
      setDraft(result);
      setEdited(undefined);
      setEditing(false);
      setManual(false);
    } finally {
      setBusy(false);
    }
  }

  async function action(kind: 'copy' | 'share' | 'mark_sent') {
    if (!ready || !note || !stub || busy) return;
    setBusy(true);
    try {
      const result = await guarded(async () => {
        if (kind === 'copy') {
          await navigator.clipboard.writeText(note.subject + '\n\n' + note.body);
          toast(t('s10.copied'));
        } else if (kind === 'share') {
          await navigator.share({ title: note.subject, text: note.body });
        } else {
          await markNoteSent(owner, stub.id);
          setSent(true);
        }
        return true;
      });
      app.telemetry.log('payroll_note_action', { action: kind, result: result ? 'success' : 'failed' });
    } finally {
      setBusy(false);
    }
  }

  return <HoursScreen id="S10" title={t('s10.title')} back={stub ? 'verdict/' + stub.id : 'pay-stubs'} task>
    {sent && <p role="status">{t('s10.sent')}</p>}
    {kind && <>
      <div class="note-write">
        <Button onClick={() => void write()} disabled={busy}><Icon name="edit_note" /><span>{t('s10.write')}</span></Button>
        <SourceChip source={source} />
      </div>
      {needsModel && <ReadModelCard gate={gate} onType={typeNote} />}
      {deviceTimedOut && !needsModel && <p role="status">{t('s10.device_timeout')}</p>}
      {draft && <>
        {!filled?.canCopy && <>
          {!ready && <p>{t('s10.unfilled')}</p>}
          <HoursInput id="payroll-name" label={t('s02.own_name')} value={name} set={setOwn} />
          <HoursInput id="payroll-employer" label={t('s02.employer_name')} value={employerName} set={setEmployer} />
        </>}
        {note && <>
          <HoursInput id="payroll-subject" label={t('s10.subject')} value={note.subject} readOnly={!editing}
            set={(subject) => setEdited({ ...note, subject })} />
          <Field id="payroll-body" label={t('s10.body')}>
            <textarea id="payroll-body" ref={bodyBox} class="input" readOnly={!editing} value={note.body} onInput={(event) => {
              setEdited({ ...note, body: event.currentTarget.value });
            }} />
          </Field>
        </>}
        <div class="btn-pair">
          <Button disabled={busy || (!note && !deviceTimedOut)} onClick={() => {
            if (!note) setEdited({ subject: '', body: '' });
            setEditing(!editing);
            if (editing) app.telemetry.log('payroll_note_action', { action: 'edit', result: 'success' });
          }}><Icon name="edit" /><span>{t(editing ? 'common.done' : 's10.edit')}</span></Button>
          <Button disabled={!ready || busy || sent} onClick={() => void action('mark_sent')}><Icon name="check" /><span>{t('s10.mark_sent')}</span></Button>
        </div>
        {/* The next step is pinned: Copy, and Share as the one filled button. */}
        <BottomAction>
          <div class="btn-pair">
            <Button disabled={!ready || busy} onClick={() => void action('copy')}><Icon name="content_copy" /><span>{t('s10.copy')}</span></Button>
            <Button kind="main" disabled={!ready || busy || !navigator.share} onClick={() => void action('share')}><Icon name="ios_share" /><span>{t('s10.share')}</span></Button>
          </div>
        </BottomAction>
      </>}
    </>}
    {data && !stub && <p>{t('s07.empty')}</p>}
  </HoursScreen>;
}
