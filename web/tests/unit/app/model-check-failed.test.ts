// @vitest-environment happy-dom
import { h, render } from 'preact';
import { act } from 'preact/test-utils';
import { afterAll, afterEach, beforeAll, expect, test, vi } from 'vitest';
import * as core from '../../../src/app/core';
import * as demoBackend from '../../../src/ai/demoBackend';
import { t } from '../../../src/app/strings';
import { AddShift } from '../../../src/screens/S04AddShift';
import { SchedulePhoto } from '../../../src/screens/S06SchedulePhoto';
import { ModelScreen } from '../../../src/screens/S20Model';
import { ModelMissing } from '../../../src/ui/modelCard';
import { openGate } from './boot';
import { readShift, zone } from '../../../src/logic/addShift';

const { app } = core;
const root = document.createElement('main');
const line = 'Could not check the on device model. Try again.';
const shiftLine = '2026-11-02: Started at 09:00 and finished at 17:30';
const availability = vi.fn(async (): Promise<demoBackend.DeviceState> => 'unavailable');
const button = (key: string) => [...root.querySelectorAll('button')].find((item) => item.textContent === t(key));

beforeAll(async () => {
  vi.spyOn(demoBackend, 'demoLanguageModel').mockReturnValue({ availability });
  history.replaceState(null, '', '/?fake=1&offline=1&seed=punch');
  await core.start();
});

afterEach(async () => {
  app.state.ask?.resolve('not_now');
  await act(() => render(null, root));
  availability.mockReset();
  await app.hybrid.gate.refresh();
});

afterAll(() => {
  app.hybrid.queue.stop();
  vi.restoreAllMocks();
});

const failCheck = () => availability.mockRejectedValue(new Error('status failed'));

test('a failed check replaces both missing-card lines and keeps Type and cloud', async () => {
  failCheck();
  window.dispatchEvent(new Event('online'));
  await openGate(core);
  await app.hybrid.gate.refresh();
  const onType = vi.fn();
  const onCloud = vi.fn();
  await act(() => render(h(ModelMissing, { onType, onCloud }), root));
  expect(root.querySelector('strong')?.textContent).toBe(line);
  expect(root.querySelector('[data-state="model-missing"] span.small')).toBeNull();
  button('gate.type_it')!.click();
  button('gate.use_cloud')!.click();
  expect(onType).toHaveBeenCalledOnce();
  expect(onCloud).toHaveBeenCalledOnce();
});

test('a failed check stays retryable and only a confirmed missing model says still none', async () => {
  await act(() => render(h(ModelScreen, {}), root));
  expect(button('gate.check')?.disabled).toBe(false);
  failCheck();
  await act(() => button('gate.check')!.click());
  await vi.waitFor(() => expect(root.querySelector('[data-gate="error"] #gate-words')?.textContent).toBe(line));
  expect(root.querySelector('[data-live="gate-check"]')?.textContent).toBe('');
  expect(root.querySelector('[data-line="still-none"]')).toBeNull();
  expect(button('gate.check')?.disabled).toBe(false);
  availability.mockResolvedValue('unavailable');
  await act(() => button('gate.check')!.click());
  await vi.waitFor(() => expect(root.querySelector('[data-line="still-none"]')?.textContent).toBe(t('gate.still_none')));
});

test('a failed shift check shows Type and leaves the input free of read errors', async () => {
  window.dispatchEvent(new Event('offline'));
  failCheck();
  await app.hybrid.gate.refresh();
  await act(() => render(h(AddShift, {}), root));
  await enterShift();
  await act(() => button('s04.read')!.click());
  await vi.waitFor(() => expect(button('s04.read')?.disabled).toBe(false));
  const card = root.querySelector('[data-state="model-missing"]');
  expect(card?.querySelector('strong')?.textContent).toBe(line);
  expect(card?.querySelector('button')?.textContent).toBe(t('gate.type_it'));
  expect(root.textContent).not.toContain(t('s04.could_not_read'));
});

test('a readiness timeout keeps the normal shift read button and cloud approval', async () => {
  window.dispatchEvent(new Event('online'));
  await openGate(core);
  vi.useFakeTimers();
  try {
    availability.mockImplementation(() => new Promise(() => {}));
    const refresh = app.hybrid.gate.refresh();
    await vi.advanceTimersByTimeAsync(5000);
    expect(await refresh).toMatchObject({ kind: 'error', reason: 'check_failed', timedOut: true });
  } finally {
    vi.useRealTimers();
  }
  const check = vi.spyOn(app.hybrid.gate, 'check')
    .mockResolvedValue({ kind: 'error', reason: 'check_failed', message: line, timedOut: true });
  const scripts = app.demo!.scripts;
  scripts.push({ match: shiftLine, steps: [{ text: JSON.stringify({ shifts: [
    { day_ref: '2026-11-02', start: '09:00', end: '17:30', break_min: 0, quotes: { start: '09:00', end: '17:30' } },
  ] }) }] });
  try {
    await act(() => render(h(AddShift, {}), root));
    await enterShift();
    expect(button('s04.read')?.disabled).toBe(false);
    await act(() => button('s04.read')!.click());
    await vi.waitFor(() => expect(app.state.ask?.desc.feature).toBe('f1_shift'));
    expect(root.querySelector('[data-state="model-missing"]')).toBeNull();
    await act(() => app.state.ask!.resolve('send'));
    await vi.waitFor(() => expect(root.textContent).toContain('In the cloud'));
    expect(root.textContent).not.toContain(t('s04.could_not_read'));
  } finally {
    check.mockRestore();
    scripts.pop();
  }
});

test('a failed schedule photo check shows the check error and keeps Type', async () => {
  failCheck();
  await act(() => render(h(SchedulePhoto, {}), root));
  await act(() => {
    const name = root.querySelector<HTMLInputElement>('#schedule-name')!;
    name.value = 'Alex';
    name.dispatchEvent(new Event('input', { bubbles: true }));
    const picture = root.querySelector<HTMLInputElement>('input[type="file"]')!;
    Object.defineProperty(picture, 'files', { value: [new File(['picture'], 'schedule.png', { type: 'image/png' })] });
    picture.dispatchEvent(new Event('change', { bubbles: true }));
  });
  expect(button('s06.read')?.disabled).toBe(false);
  await act(() => button('s06.read')!.click());
  await vi.waitFor(() => expect(root.querySelector('[role="status"]')?.textContent).toBe(line));
  expect(button('s06.type')?.disabled).toBe(false);
});

test('an old failed check does not skip the phone model when it answers now', async () => {
  availability.mockResolvedValue('available');
  const run = vi.spyOn(app.hybrid.router, 'run').mockResolvedValue({ source: 'device', sourceReported: true, value: { shifts: [
    { day_ref: '2026-11-02', start: '09:00', end: '17:30', break_min: 0, quotes: { start: '09:00', end: '17:30' } },
  ] } } as never);
  try {
    const result = await readShift(shiftLine, '2026-11-14', zone(), { kind: 'error', reason: 'check_failed', message: line });
    expect(run).toHaveBeenCalledOnce();
    expect(result).toMatchObject({ kind: 'proposal', source: 'device' });
  } finally {
    run.mockRestore();
  }
});

async function enterShift() {
  await act(() => {
    const field = root.querySelector<HTMLInputElement>('#shift-line')!;
    field.value = shiftLine;
    field.dispatchEvent(new Event('input', { bubbles: true }));
  });
}
