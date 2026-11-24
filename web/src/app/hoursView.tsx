import { useEffect, useState } from 'preact/hooks';
import type { ComponentChildren, JSX } from 'preact';
import { Field, t } from '../ui/parts';
import { Icon, ScreenHead } from '../ui/frame';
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

/** A screen: the kit's head (Back in the header's first row, the large title), then its content. A task screen (a form,
 *  a review, a note) has no tab bar. */
export function HoursScreen({ id, title, back, task, children }: {
  id: string; title: string; back?: string; task?: boolean; children: ComponentChildren;
}) {
  return <section data-screen={id} class="stack hours-screen" onPointerDownCapture={(event) => {
    const target = event.target as Element;
    const field = document.activeElement;
    // Keep the bottom bar from returning under the pointer before the button receives its click.
    if (!matches('wide') && target.closest('button') &&
      field?.matches('input, textarea') && event.currentTarget.contains(field)) event.preventDefault();
  }}>
    <ScreenHead title={title} back={back ? () => go(back) : undefined} task={task} />
    {children}
  </section>;
}

export function HoursInput({ id, label, value, set, type = 'text', min, max, step, required, placeholder, hint, readOnly, icon }: {
  id: string; label: string; value: string; set: (s: string) => void; type?: 'text' | 'date' | 'time' | 'number';
  min?: string | number; max?: string | number; step?: string | number; required?: boolean; placeholder?: string; hint?: string; readOnly?: boolean;
  /** An icon turns the field into a row on a punch card: the icon and the label at the left, the field at the right. */
  icon?: string;
}) {
  const attrs = { type, min, max, step, required, placeholder, readOnly } as JSX.IntrinsicElements['input'];
  const input = <input {...attrs} id={id} class="input" value={value} onInput={(event) => set(event.currentTarget.value)}
    onKeyDown={type === 'date' || type === 'time' ? tabFromPicker : undefined} />;
  if (!icon) return <Field id={id} label={label} hint={hint}>{input}</Field>;
  return <div class="field row-field">
    <label for={id} class="row-label"><Icon name={icon} /><span>{label}</span></label>
    {input}
    {hint && <span class="small row-hint">{hint}</span>}
  </div>;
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
