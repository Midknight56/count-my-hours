// @vitest-environment happy-dom
import { h, render, type ComponentChild } from 'preact';
import { act } from 'preact/test-utils';
import { afterAll, beforeAll, expect, test, vi } from 'vitest';
import * as core from '../../../src/app/core';
import { builtinNote } from '@shared/logic/slots';
import { readShiftByRules } from '@shared/logic/shiftRules';
import { openGate } from './boot';
import { t } from '../../../src/app/strings';
import { AddShift } from '../../../src/screens/S04AddShift';
import { SchedulePhoto } from '../../../src/screens/S06SchedulePhoto';
import { StubCheck } from '../../../src/screens/S08StubCheck';
import { PayrollNote } from '../../../src/screens/S10PayrollNote';

const { app, cloudOpen, start } = core;
const root = document.createElement('main');
const button = (key: string) => [...root.querySelectorAll('button')].find((item) => item.textContent === t(key));
const shiftLine = '2026-11-02: Started at 09:00 and finished at 17:30';

async function enter(selector: string, value: string) {
  await act(() => {
    const field = root.querySelector<HTMLInputElement | HTMLTextAreaElement>(selector)!;
    field.value = value;
    field.dispatchEvent(new Event('input', { bubbles: true }));
  });
}

beforeAll(async () => {
  history.replaceState(null, '', '/?fake=1&device=downloadable&offline=1&seed=punch');
  await start();
  expect(app.state.gate.kind).toBe('downloadable');
});

afterAll(() => app.hybrid.queue.stop());

test.each<[string, () => ComponentChild, string?]>([
  ['shift line', () => h(AddShift, {})],
  ['stub paste', () => h(StubCheck, {}), 's08.paste'],
  ['stub photo', () => h(StubCheck, {}), 's08.photo'],
  ['payroll note', () => h(PayrollNote, { id: 'stub-nov2' })],
])('%s explains model readiness and offers manual entry and download', async (name, screen, tab) => {
  const get = vi.spyOn(app.hybrid.gate, 'get');
  try {
    await act(() => render(screen(), root));
    if (tab) await act(() => button(tab)!.click());
    if (name === 'shift line') {
      await enter('#shift-line', shiftLine);
      expect(button('s04.read')?.disabled).toBe(false);
      await act(() => button('s04.read')!.click());
    }
    if (name === 'stub paste') {
      await enter('#stub-paste', 'Gross pay $480.00');
      const submit = [...root.querySelectorAll('button')].filter((item) => item.textContent === t('s08.paste')).at(-1)!;
      expect(submit.disabled).toBe(false);
      await act(() => submit.click());
    }
    if (name === 'stub photo') expect(button('s06.camera')).toBeUndefined();
    if (name === 'payroll note') {
      await vi.waitFor(() => expect(button('s10.write')).toBeDefined());
      expect(button('s10.write')?.disabled).toBe(false);
      await act(() => button('s10.write')!.click());
      await vi.waitFor(() => expect(root.querySelector('#payroll-body')).not.toBeNull());
    }
    await vi.waitFor(() => expect(root.textContent).toContain(t('gate.downloadable')));
    expect(root.textContent).not.toContain(t('s04.could_not_read'));
    expect(button('gate.get')).toBeDefined();
    expect(root.querySelector('[data-state="model-missing"] button')).not.toBeNull();
    expect(button('gate.use_cloud')).toBeUndefined();
    expect(get).not.toHaveBeenCalled();
  } finally {
    await act(() => render(null, root));
    get.mockRestore();
  }
});

test('schedule photo keeps the main screen controls when the model is unavailable', async () => {
  try {
    await act(() => render(h(SchedulePhoto, {}), root));
    expect(button('s06.camera')?.disabled).toBe(false);
    expect(button('s06.type')?.disabled).toBe(false);
    expect(button('gate.get')).toBeUndefined();
  } finally {
    await act(() => render(null, root));
  }
});

test('Get the model starts on tap and hand entry stays available on a failed download', async () => {
  const demo = app.demo!;
  let fail!: (reason: Error) => void;
  const download = vi.spyOn(demo, 'initializeDeviceModel')
    .mockImplementation(() => new Promise<void>((_resolve, reject) => { fail = reject; }));
  try {
    await act(() => render(h(AddShift, {}), root));
    expect(download).not.toHaveBeenCalled();
    await act(() => button('gate.get')!.click());
    expect(download).toHaveBeenCalledOnce();
    expect(root.textContent).toContain(t('gate.downloading', { pct: 0 }));
    expect(button('gate.type_it')?.disabled).toBe(false);
    expect(button('gate.get')).toBeUndefined();
    await act(async () => {
      fail(new Error('download failed'));
      await vi.waitFor(() => expect(app.state.gate.kind).toBe('error'));
    });
    expect(root.textContent).toContain(t('gate.error'));
    expect(button('gate.type_it')?.disabled).toBe(false);
    await act(async () => { await app.hybrid.gate.refresh(); });
    expect(app.state.gate.kind).toBe('downloadable');
    expect(button('gate.get')).toBeDefined();

    demo.state = 'unavailable';
    await act(async () => { await app.hybrid.gate.refresh(); });
    expect(root.textContent).toContain(t('gate.unavailable'));
    expect(button('gate.type_it')?.disabled).toBe(false);
    expect(button('gate.get')).toBeUndefined();
  } finally {
    await act(() => render(null, root));
    demo.state = 'downloadable';
    await app.hybrid.gate.refresh();
    download.mockRestore();
  }
});

test.each([
  ['shift', () => h(AddShift, {}), 's04.read', 'f1_shift', { shifts: [
    { day_ref: '2026-11-02', start: '09:00', end: '17:30', break_min: 0, quotes: { start: '09:00', end: '17:30' } },
  ] }],
  ['payroll note', () => h(PayrollNote, { id: 'stub-nov2' }), 's10.write', 'f5_note', builtinNote()],
] as const)('%s uses the normal button and approval when only the cloud is ready', async (_name, screen, key, feature, answer) => {
  window.dispatchEvent(new Event('online'));
  await openGate(core);
  expect(cloudOpen()).toBe(true);
  const scripts = app.demo!.scripts;
  scripts.push({ match: feature === 'f1_shift' ? shiftLine : '', steps: [{ text: JSON.stringify(answer) }] });
  try {
    await act(() => render(screen(), root));
    if (feature === 'f1_shift') {
      expect(readShiftByRules(shiftLine, '2026-11-02', 'UTC')).toBeNull();
      await enter('#shift-line', shiftLine);
    }
    await vi.waitFor(() => expect(button(key)?.disabled).toBe(false));
    await act(() => button(key)!.click());
    await vi.waitFor(() => expect(app.state.ask?.desc.feature).toBe(feature));
    expect(root.querySelector('[data-state="model-missing"]')).toBeNull();
    await act(() => app.state.ask!.resolve('send'));
    await vi.waitFor(() => expect(root.textContent).toContain('In the cloud'));
  } finally {
    app.state.ask?.resolve('not_now');
    await act(() => render(null, root));
    scripts.pop();
  }
});
