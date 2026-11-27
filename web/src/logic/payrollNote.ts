import { builtinNote, checkNote, cloudBody, fillNote, type GapKind, type Note, type SlotValues } from '@shared/logic/slots';
import type { OwnerStore } from '../data/ownerStore';
import { HybridError, plainAnswer } from '@kit';
import { app, cloudOpen } from '../app/core';
import { prompts } from '../ai/features';

export async function writeNote(kind: GapKind,
  onSource?: (source: 'device' | 'cloud' | 'unknown' | 'builtin', deviceTimedOut: boolean) => void): Promise<Note> {
  const body = cloudBody(kind, 'polite');
  let deviceTimedOut = false;
  try {
    const cloud = cloudOpen() && app.state.online;
    const checking = app.state.gate.kind === 'checking';
    if (body && (cloud || !checking)) {
      const result = await app.hybrid.router.run<Note>('f5_note', { prompt: prompts.note + '\n' + JSON.stringify(body) },
        { mode: cloud ? checking ? 'ONLY_IN_CLOUD' : 'PREFER_IN_CLOUD' : 'ONLY_ON_DEVICE' });
      // The model's words as plain text: they are shown, copied and shared.
      const plain = result.value && { subject: plainAnswer(result.value.subject), body: plainAnswer(result.value.body) };
      if (plain && checkNote(plain) && !/\p{L}\s*[\u2010-\u2015-]\s*\p{L}/u.test(plain.subject + '\n' + plain.body)) {
        onSource?.(result.sourceReported ? result.source : 'unknown', false);
        return plain;
      }
    }
  } catch (error) {
    deviceTimedOut = error instanceof HybridError && error.kind === 'timeout' && error.source === 'device';
  }
  onSource?.('builtin', deviceTimedOut);
  return builtinNote();
}

export function noteActions(template: Note, values: SlotValues) {
  const note = fillNote(template, values);
  return { note, canCopy: !!note, canShare: !!note };
}

function pendingSent(store: OwnerStore, id: string, value?: 'pending' | 'clear') {
  const key = 'note-sent:' + store.ownerKey + ':' + id;
  try {
    if (value === 'pending') sessionStorage.setItem(key, '1');
    if (value === 'clear') sessionStorage.removeItem(key);
    return sessionStorage.getItem(key) === '1';
  } catch {
    return false;
  }
}

export async function markNoteSent(store: OwnerStore, id: string) {
  // A reload can interrupt the device write after the click. Recover it on the same tab.
  pendingSent(store, id, 'pending');
  try {
    await store.put('private', 'note-sent:' + id, true);
  } finally {
    pendingSent(store, id, 'clear');
  }
}

export async function isNoteSent(store: OwnerStore, id: string) {
  if (await store.get('private', 'note-sent:' + id) === true) {
    pendingSent(store, id, 'clear');
    return true;
  }
  if (!pendingSent(store, id)) return false;
  await markNoteSent(store, id);
  return true;
}
