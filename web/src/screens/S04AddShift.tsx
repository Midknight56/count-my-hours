import { useRef, useState } from 'preact/hooks';
import type { ComponentChildren } from 'preact';
import type { Shift as ShiftRow } from '@shared/logic/record';
import { todayIso } from '../app/format';
import { app, cloudOpen, guarded, useApp } from '../app/core';
import { HoursInput, HoursScreen, hoursRepo } from '../app/hoursView';
import { go } from '../app/route';
import type { HoursWorkspace } from '../data/hours';
import { BottomAction, Button, SourceChip, t, type ChipSource } from '../ui/parts';
import { offerShiftCloud, readShift, shiftFromFields, zone } from '../logic/addShift';
import { ReadModelCard } from '../ui/modelCard';
import { displayWords } from '../logic/hoursDates';
import type { leftOutRows } from '../logic/leftOutRows';

function fromShift(shift: Pick<ShiftRow, 'date' | 'start' | 'end' | 'unpaid_break_min'>) {
  return { date: shift.date, start: shift.start.slice(11, 16), end: shift.end.slice(11, 16), pause: String(shift.unpaid_break_min) };
}

export type ShiftDraft = ReturnType<typeof fromShift>;
const blank = (): ShiftDraft => ({ date: todayIso(), start: '', end: '', pause: '0' });

export function ShiftFields({ value, onChange, prefix, screen, lead }: {
  value: ShiftDraft; onChange: (next: ShiftDraft) => void; prefix: string; screen: 's04' | 's05' | 's06'; lead?: ComponentChildren;
}) {
  const fields = [['date', 'date', 'date', 'event'], ['start', 'start', 'time', 'schedule'], ['end', 'end', 'time', 'schedule'], ['pause', 'break', 'number', 'edit']] as const;
  // The date and times sit on a punch card, one row each, with its icon.
  return <div class="punch punch-rows">{lead}{fields.map(([key, label, type, icon]) =>
    <HoursInput key={key} id={prefix + '-' + key} label={t((screen === 's06' ? 's04' : screen) + '.' + label)} icon={icon}
      value={value[key]} set={(text) => onChange({ ...value, [key]: text })} type={type} min={type === 'number' ? 0 : undefined} required />
  )}</div>;
}

export function AddShift() {
  const { gate, online } = useApp();
  const needsModel = gate.kind !== 'available' && !(online && cloudOpen());
  const [line, setLine] = useState('');
  const [drafts, setDrafts] = useState([blank()]);
  const [typed, setTyped] = useState(false);
  const [source, setSource] = useState<ChipSource>(null);
  const [pending, setPending] = useState<'read' | 'save' | null>(null);
  const [message, setMessage] = useState('');
  const [leftOut, setLeftOut] = useState<ReturnType<typeof leftOutRows>>([]);
  const form = useRef<HTMLFormElement>(null);

  function manual(word = '') {
    setDrafts([blank()]);
    setTyped(false);
    setSource(null);
    setMessage(word);
    setLeftOut([]);
  }

  function couldNotRead() {
    manual('s04.could_not_read');
    focusStart();
  }

  function focusStart() {
    const start = form.current?.elements.namedItem('add-shift-0-start');
    if (start instanceof HTMLInputElement) start.focus();
  }

  async function read() {
    const input = line.trim();
    if (!input || pending) return;
    const owner = app.store;
    const today = todayIso();
    setPending('read');
    setMessage('');
    setLeftOut([]);
    setSource(null);
    try {
      let result = await readShift(input, today, zone());
      if (result.kind === 'pickers' && result.reason === 'no_model' && owner === app.store) {
        const workspace = app.repo.snap().workspace as HoursWorkspace | null;
        result = await offerShiftCloud(input, today, workspace ?? {});
      }
      if (owner !== app.store) return;
      app.telemetry.log('shift_read', { source: result.source, rows: Math.min(999, result.shifts.length),
        result: result.kind === 'proposal' ? 'success' : 'blocked' });
      if (result.kind === 'pickers') couldNotRead();
      else {
        setDrafts(result.shifts.map(fromShift));
        setTyped(true);
        setSource(result.reported ? result.source : 'unknown');
      }
      if ('leftOut' in result) setLeftOut(result.leftOut);
    } catch {
      if (owner === app.store) couldNotRead();
    } finally {
      setPending(null);
    }
  }

  async function save() {
    if (pending) return;
    const timeZone = zone();
    const proposed = drafts.map((d) => shiftFromFields(d.date, d.start, d.end, Number(d.pause), timeZone));
    if (proposed.some((shift) => shift === null)) { setMessage('s04.bad_shift'); return; }
    setPending('save');
    try {
      const source = typed ? 'typed' : 'picker';
      const rows = await guarded(() => hoursRepo().addShifts(proposed.map((shift) => ({
        ...shift!, note: '', source, planned: false, struck: false,
      }))));
      if (rows?.length) {
        for (const _ of rows) app.telemetry.log('shift_save', { source });
        go('shift/' + rows[0].id);
      }
    } finally {
      setPending(null);
    }
  }

  return <HoursScreen id="S4" title={t('s04.title')} back="home" task>
    <div class="stack">
      <HoursInput id="shift-line" label={t('s04.line')} value={line} set={setLine} placeholder={t('s04.example')} />
      <div class="btn-pair">
        <Button onClick={() => void read()} disabled={pending !== null || !line.trim()}>{t('s04.read')}</Button>
        {typed && <Button disabled={pending !== null} onClick={() => manual()}>{t('s04.manual')}</Button>}
      </div>
    </div>
    {needsModel && <ReadModelCard gate={gate} onType={focusStart} />}
    {(pending === 'read' || (message && !(needsModel && message === 's04.could_not_read'))) &&
      <p role="status">{t(pending === 'read' ? 'common.reading' : message)}</p>}
    {leftOut.map(({ index, name }) => <p role="status" key={index}>
      {name ? t('common.left_out_named', { name: displayWords(name) }) : t('common.left_out_row', { row: index })}
    </p>)}
    <form ref={form} class="stack" onSubmit={(event) => { event.preventDefault(); void save(); }}>
      {drafts.map((draft, index) => <ShiftFields key={index} value={draft} prefix={'add-shift-' + index} screen="s04" lead={index === 0 ? <SourceChip source={source} /> : undefined}
        onChange={(next) => setDrafts(drafts.map((value, i) => i === index ? next : value))} />)}
      <BottomAction><Button kind="main" wide type="submit" disabled={pending !== null}>{t('s04.save')}</Button></BottomAction>
    </form>
  </HoursScreen>;
}
