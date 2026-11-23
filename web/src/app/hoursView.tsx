import { useEffect, useState } from 'preact/hooks';
import type { ComponentChildren, JSX } from 'preact';
import { Button, Field, t } from '../ui/parts';
import { matches } from '../ui/theme';
import { app, kickSync, useApp } from './core';
import { go } from './route';
import { createHours, type HoursWorkspace } from '../data/hours';
import { readPaycheck } from '../logic/readPaycheck';

export const hoursRepo = () => createHours(app.repo, app.store, undefined, () => void kickSync());

export function usePaycheckReader() {
  const [photoReady, setPhotoReady] = useState(false);
  async function checkPhoto() {
    const ready = (await app.hybrid.gate.check(['text', 'image'])).kind === 'available';
    setPhotoReady(ready);
    return ready;
  }
  const read = (source: Parameters<typeof readPaycheck>[0]) => readPaycheck(source);
  return { checkPhoto, photoReady, read };
}

export function useHours() {
  const state = useApp();
  const workspace = state.snap.workspace as HoursWorkspace | null;
  const store = app.store;
  const [loaded, setLoaded] = useState<{ store: typeof store; id: string;
    data: Awaited<ReturnType<ReturnType<typeof hoursRepo>['read']>> }>();
  useEffect(() => {
    let current = true;
    if (workspace) void hoursRepo().read().then((data) => {
      if (current) setLoaded({ store, id: workspace.id, data });
    }).catch(() => undefined);
    return () => { current = false; };
  }, [state.snap, store]);
  const data = loaded && loaded.store === store && loaded.id === workspace?.id ? loaded.data : undefined;
  return { workspace, data, online: state.online, gate: state.gate };
}

export function Back({ to }: { to: string }) {
  return <Button small class="backbtn" onClick={() => go(to)}>{t('common.back')}</Button>;
}

export function HoursScreen({ id, title, back, children }: {
  id: string; title: string; back?: string; children: ComponentChildren;
}) {
  return <section data-screen={id} class="stack hours-screen" onPointerDownCapture={(event) => {
    const target = event.target as Element;
    const field = document.activeElement;
    // Keep the bottom bar from returning under the pointer before the button receives its click.
    if (!matches('wide') && target.closest('button') &&
      field?.matches('input, textarea') && event.currentTarget.contains(field)) event.preventDefault();
  }}>
    {back && <Back to={back} />}
    <h1 class="title">{title}</h1>
    {children}
  </section>;
}

export function HoursInput({ id, label, value, set, type = 'text', min, max, step, required, placeholder, hint, readOnly }: {
  id: string; label: string; value: string; set: (s: string) => void; type?: 'text' | 'date' | 'time' | 'number';
  min?: string | number; max?: string | number; step?: string | number; required?: boolean; placeholder?: string; hint?: string; readOnly?: boolean;
}) {
  const attrs = { type, min, max, step, required, placeholder, readOnly } as JSX.IntrinsicElements['input'];
  return <Field id={id} label={label} hint={hint}>
    <input {...attrs} id={id} class="input" value={value} onInput={(event) => set(event.currentTarget.value)}
      onKeyDown={type === 'date' || type === 'time' ? tabFromPicker : undefined} />
  </Field>;
}

function tabFromPicker(event: KeyboardEvent & { currentTarget: HTMLInputElement }) {
  if (event.key !== 'Tab' || event.ctrlKey || event.altKey || event.metaKey || event.defaultPrevented) return;
  const field = event.currentTarget;
  const screen = field.closest('.hours-screen');
  if (!screen) return;
  const fields = Array.from(screen.querySelectorAll<HTMLElement>('button, a[href], input, select, textarea, summary'))
    .filter((control) => control.tabIndex === 0 && !control.matches(':disabled') && control.getClientRects().length);
  const next = fields[fields.indexOf(field) + (event.shiftKey ? -1 : 1)];
  if (!next) return;
  // Arrow keys still move between the native date and time segments. Tab moves between fields.
  event.preventDefault();
  next.focus();
}
