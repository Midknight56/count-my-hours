// @vitest-environment happy-dom
import { createElement, render } from 'preact';
import { act } from 'preact/test-utils';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { AddShift } from '../../src/screens/S04AddShift';
import { t } from '../../src/app/strings';

const { run, state } = vi.hoisted(() => ({
  run: vi.fn(),
  state: { gate: { kind: 'available' }, online: false },
}));
vi.mock('../../src/app/core', () => ({
  app: { store: {}, telemetry: { log: vi.fn() }, hybrid: { router: { run } } },
  useApp: () => state,
}));

const input = (id: string) => document.querySelector<HTMLInputElement>('#' + id)!;
beforeEach(() => {
  vi.useFakeTimers();
  run.mockReset().mockImplementation(() => new Promise(() => {}));
  act(() => render(createElement(AddShift, {}), document.body));
});
afterEach(() => {
  act(() => render(null, document.body));
  vi.useRealTimers();
});

function read(line: string) {
  const field = input('shift-line');
  act(() => {
    field.value = line;
    field.dispatchEvent(new Event('input', { bubbles: true }));
  });
  act(() => Array.from(document.querySelectorAll('button')).find((button) => button.textContent === t('s04.read'))!.click());
}

it.each(['timeout', 'failed', 'refused', 'empty'])('shows the picker message and focuses Start after %s', async (outcome) => {
  if (outcome === 'failed') run.mockRejectedValueOnce(new Error('device failed'));
  if (outcome === 'refused') run.mockResolvedValueOnce({ why: 'checks' });
  if (outcome === 'empty') run.mockResolvedValueOnce({ value: { shifts: [] } });
  read('Worked a long shift');
  expect(run).toHaveBeenCalledOnce();
  await act(async () => { await vi.advanceTimersByTimeAsync(20_000); });
  expect(document.querySelector('[role=status]')?.textContent).toBe('Could not read that line. Pick the times by hand.');
  expect(document.activeElement).toBe(input('add-shift-0-start'));
});

it('fills the rules fields without calling the router', async () => {
  read('9 to 5:30, half hour lunch');
  await act(async () => {});
  expect(run).not.toHaveBeenCalled();
  expect(input('add-shift-0-start').value).toBe('09:00');
  expect(input('add-shift-0-end').value).toBe('17:30');
  expect(input('add-shift-0-pause').value).toBe('30');
  expect(document.querySelector('[data-chip=rules]')?.textContent).toBe('Read by rules');
});
