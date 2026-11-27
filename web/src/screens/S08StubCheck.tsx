import { useRef, useState } from 'preact/hooks';
import { app, guarded } from '../app/core';
import { HoursInput, HoursScreen, hoursRepo, useHours, usePaycheckReader } from '../app/hoursView';
import { go } from '../app/route';
import { Button, Field, SourceChip, t, type ChipSource } from '../ui/parts';
import { canUsePhoto, photoPart } from '../logic/photos';
import { emptyStub, stubFields, stubKeys, stubLabels, type StubInputs } from '../logic/stub';
import { savedVerdict, stubVerdict } from '../logic/verdict';
import { displayWords } from '../logic/hoursDates';
import { ReadModelCard, usePhotoGate } from '../ui/modelCard';

type Input = 'photo' | 'paste' | 'type';

export function StubCheck() {
  const { workspace, data, gate } = useHours();
  const reader = usePaycheckReader();
  const [input, setInput] = useState<Input>('type');
  const [values, setValues] = useState(emptyStub);
  const [quotes, setQuotes] = useState<Partial<StubInputs>>({});
  const [text, setText] = useState('');
  const [raw, setRaw] = useState<{ stub_text?: string; stub_picture?: string }>({});
  const [side, setSide] = useState<'device' | 'typed'>('typed');
  const [source, setSource] = useState<ChipSource>(null);
  const [message, setMessage] = useState('');
  const [busy, setBusy] = useState(false);
  const photoInput = useRef<HTMLInputElement>(null);
  const photos = canUsePhoto();
  const photoGate = usePhotoGate(input === 'photo');

  async function select(next: Input) {
    setInput(next);
    setMessage('');
    if (next === 'photo' && app.state.gate.kind !== 'checking') {
      setBusy(true);
      try {
        if (!await reader.checkPhoto()) setMessage('s08.no_model');
      } finally { setBusy(false); }
    }
    if (next === 'type') {
      app.telemetry.log('stub_read', { source: 'typed', input: 'type', result: 'success' });
    }
  }

  async function read(input: Exclude<Input, 'type'>, file?: File) {
    if (busy || app.state.gate.kind === 'checking') return;
    setBusy(true);
    setMessage('');
    let completed = false;
    const owner = app.store;
    try {
      const value = input === 'photo' ? file && await photoPart(file) : text.trim();
      if (!value) return;
      if (owner !== app.store) return;
      setRaw(typeof value === 'string' ? { stub_text: value } : { stub_picture: value.base64 });
      const read = await reader.read(value);
      if (!read || owner !== app.store) return;
      setValues(read.inputs);
      setQuotes(read.quotes);
      setSource(read.source);
      setSide('device');
      setMessage('s08.review');
      completed = true;
    } finally {
      if (owner === app.store) {
        if (!completed) setMessage('s08.no_model');
        app.telemetry.log('stub_read', { source: completed ? 'device' : 'none', input, result: completed ? 'success' : 'blocked' });
      }
      setBusy(false);
    }
  }

  async function save() {
    if (!workspace || busy) return;
    setBusy(true);
    try {
      const fields = stubFields(values);
      const result = savedVerdict(stubVerdict(workspace, (data?.records ?? []).map(({ shift }) => shift), fields));
      const id = crypto.randomUUID();
      const saved = await guarded(async () => {
        await hoursRepo().putStub({ ...fields, quotes, side, verdict: result, id, at: new Date().toISOString() }, raw);
        return true;
      });
      if (saved) {
        app.telemetry.log('stub_check', { state: result.state });
        go('verdict/' + id);
      }
    } finally {
      setBusy(false);
    }
  }

  return <HoursScreen id="S8" title={t('s08.title')} back="pay-stubs" task>
    <div class="row-btns">
      {photos && <Button aria-pressed={input === 'photo'} disabled={busy} onClick={() => select('photo')}>{t('s08.photo')}</Button>}
      <Button aria-pressed={input === 'paste'} disabled={busy} onClick={() => select('paste')}>{t('s08.paste')}</Button>
      <Button aria-pressed={input === 'type'} disabled={busy} onClick={() => select('type')}>{t('s08.type')}</Button>
    </div>
    {input !== 'type' && <ReadModelCard gate={input === 'photo' ? photoGate : gate} onType={() => void select('type')} />}
    {input === 'photo' && gate.kind !== 'checking' && (reader.photoReady || photoGate?.kind === 'available') && <>
      <input ref={photoInput} type="file" accept="image/jpeg,image/png" capture="environment" disabled={busy}
        onChange={(event) => { void read('photo', event.currentTarget.files?.[0]).catch(() => setMessage('s08.no_model')); }} />
      <Button disabled={busy} onClick={() => photoInput.current?.click()}>{t('s06.camera')}</Button>
    </>}
    {input === 'paste' && <>
      <Field id="stub-paste" label={t('s08.paste_label')}>
        <textarea id="stub-paste" class="input" value={text} onInput={(event) => setText(event.currentTarget.value)} />
      </Field>
      <Button disabled={busy || !text.trim() || gate.kind === 'checking'} onClick={() => void read('paste').catch(() => setMessage('s08.no_model'))}>{t('s08.paste')}</Button>
    </>}
    {message && <p role="status">{t(message)}</p>}
    <SourceChip source={source} />
    <form class="stack" onSubmit={(event) => { event.preventDefault(); void save(); }}>
      {stubKeys.map((key, index) => {
        const quote = quotes[key];
        return <HoursInput key={key} id={'stub-' + key} label={t(`s08.${stubLabels[index]}`)} value={values[key]}
          type={index < 2 ? 'date' : 'number'} min={index < 2 ? undefined : 0} max={index === 2 || index === 3 ? 400 : undefined}
          step={index < 2 ? undefined : 'any'} hint={quote ? t('s08.quote') + ': ' + displayWords(quote) : side === 'device' && !values[key] ? t('s08.blank') : undefined}
          set={(next) => {
            setValues({ ...values, [key]: next });
            setQuotes({ ...quotes, [key]: undefined });
          }} />;
      })}
      <Button type="submit" kind="main" disabled={busy || !data}>{t('s08.check')}</Button>
    </form>
  </HoursScreen>;
}
