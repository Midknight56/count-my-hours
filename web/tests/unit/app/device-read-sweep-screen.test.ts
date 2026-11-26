// @vitest-environment happy-dom
import { h, render } from 'preact';
import { act } from 'preact/test-utils';
import { afterAll, afterEach, beforeAll, expect, test, vi } from 'vitest';
import sweep from '@shared/fixtures/ai/device-read-sweep.json';
import workspaceFields from '@shared/fixtures/workspace_fields.sample.json';
import { app, start } from '../../../src/app/core';
import { t } from '../../../src/app/strings';
import { AddShift } from '../../../src/screens/S04AddShift';
import { SchedulePhoto } from '../../../src/screens/S06SchedulePhoto';
import { StubCheck } from '../../../src/screens/S08StubCheck';

const recorded = (id: string) => sweep.cases.find((row) => row.id === 'cmh-' + id)!;
const root = document.createElement('main');
const field = (id: string) => root.querySelector<HTMLInputElement>('#' + id)!;
const button = (key: string) => Array.from(root.querySelectorAll('button')).filter((item) => item.textContent === t(key)).at(-1)!;
const click = (key: string) => act(() => button(key).click());
const answer = (text: string, match: string) => app.demo!.scripts.push({ match, steps: [{ text }] });

beforeAll(async () => {
  history.replaceState(null, '', '/?fake=1&device=available&offline=1');
  document.body.append(root);
  await start();
  await app.repo.createWorkspace({ ...workspaceFields, name: 'My job', name_on_schedule: 'Jo' });
});
afterEach(async () => {
  await act(() => render(null, root));
  app.demo!.scripts.length = 0;
});
afterAll(() => {
  app.hybrid.queue.stop();
  root.remove();
});

async function picture() {
  await vi.waitFor(() => expect(root.querySelector('input[type="file"]')).not.toBeNull());
  await act(() => {
    const input = root.querySelector<HTMLInputElement>('input[type="file"]')!;
    Object.defineProperty(input, 'files', { value: [new File(['picture'], 'read.png', { type: 'image/png' })] });
    input.dispatchEvent(new Event('change', { bubbles: true }));
  });
}

function enter(id: string, value: string) {
  return act(() => {
    field(id).value = value;
    field(id).dispatchEvent(new Event('input', { bubbles: true }));
  });
}

test('paste shows the supported stub fields and points out a blank', async () => {
  const row = recorded('stub-03');
  answer(row.raw[0]!, row.args.text!);
  await act(() => render(h(StubCheck, {}), root));
  await click('s08.paste');
  await enter('stub-paste', row.args.text!);
  await click('s08.paste');
  await vi.waitFor(() => expect(field('stub-gross').value).toBe('740'));
  expect(field('stub-overtime_hours').value).toBe('');
  expect(field('stub-overtime_hours').parentElement?.textContent).toContain(t('s08.blank'));
  expect(root.textContent).toContain(t('s08.review'));
});

test('photo shows the quoted dates and leaves the unquoted gross blank', async () => {
  answer(recorded('stubphoto-02').raw[0]!, 'pay stub');
  await act(() => render(h(StubCheck, {}), root));
  await click('s08.photo');
  await picture();
  await vi.waitFor(() => expect(field('stub-period_end').value).toBe('2026-10-14'));
  expect(field('stub-gross').value).toBe('');
  expect(field('stub-gross').parentElement?.textContent).toContain(t('s08.blank'));
  expect(root.textContent).toContain(t('s08.review'));
});

test('schedule names the dropped day and shows the two good days', async () => {
  answer(recorded('schedule-06').raw[0]!, 'Name as written: Jo');
  await act(() => render(h(SchedulePhoto, {}), root));
  await picture();
  await click('s06.read');
  await vi.waitFor(() => expect(root.textContent).toContain('13 Oct was left out.'));
  expect(field('schedule-0-start').value).toBe('07:00');
  expect(field('schedule-1-end').value).toBe('22:00');
});

test('schedule with no worked days names each omitted row and offers no proposals', async () => {
  answer(recorded('schedule-10').raw[0]!, 'Name as written: Jo');
  await act(() => render(h(SchedulePhoto, {}), root));
  await picture();
  await click('s06.read');
  await vi.waitFor(() => expect(root.textContent).toContain('Thu 10/15 was left out.'));
  expect(root.textContent).toContain('Mon 10/12 was left out.');
  expect(root.textContent).toContain('Tue 10/13 was left out.');
  expect(root.querySelector('#schedule-0-start')).toBeNull();
});

test('a half-filled schedule shows the copied time and asks for the other time', async () => {
  const day = '12 Oct';
  answer(JSON.stringify({ days: [{ day, start_written: '7 AM', start: '19:00', end: '15:30' }] }), 'Name as written: Jo');
  await act(() => render(h(SchedulePhoto, {}), root));
  await picture();
  await click('s06.read');
  await vi.waitFor(() => expect(root.textContent).toContain(t('s06.enter_times', { day })));
  expect(field('schedule-0-start').value).toBe('07:00');
  expect(field('schedule-0-end').value).toBe('');
});

test('shift shows midnight and names a malformed second shift left out', async () => {
  const row = recorded('shift-07');
  const valid = JSON.parse(row.raw[0]!.split('\n').slice(1, -1).join('\n'));
  valid.shifts.push({ day_ref: 'Saturday', start: 'no start' });
  answer(JSON.stringify(valid), row.args.line!);
  await act(() => render(h(AddShift, {}), root));
  await enter('shift-line', row.args.line!);
  await click('s04.read');
  await vi.waitFor(() => expect(root.textContent).toContain('Saturday was left out.'));
  expect(field('add-shift-0-start').value).toBe('12:00');
  expect(field('add-shift-0-end').value).toBe('00:00');
});
