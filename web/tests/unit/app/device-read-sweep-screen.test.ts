// @vitest-environment happy-dom
import { h, render } from 'preact';
import { act } from 'preact/test-utils';
import { afterAll, afterEach, beforeAll, expect, test, vi } from 'vitest';
import sweep from '@shared/fixtures/ai/device-read-sweep.json';
import recount from '@shared/fixtures/ai/phone-recount.json';
import workspaceFields from '@shared/fixtures/workspace_fields.sample.json';
import { app, start } from '../../../src/app/core';
import { hoursRepo } from '../../../src/app/hoursView';
import { t } from '../../../src/app/strings';
import { AddShift } from '../../../src/screens/S04AddShift';
import { SchedulePhoto } from '../../../src/screens/S06SchedulePhoto';
import { StubCheck } from '../../../src/screens/S08StubCheck';

const recorded = (id: string) => sweep.cases.find((row) => row.id === 'cmh-' + id)!;
const recounted = (id: string) => recount.cases.find((row) => row.id === 'cmh-' + id)!;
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

test('schedule shows the two days with valid times', async () => {
  answer(recorded('schedule-06').raw[0]!, 'Name as written: Jo');
  await act(() => render(h(SchedulePhoto, {}), root));
  await picture();
  await click('s06.read');
  await vi.waitFor(() => expect(field('schedule-0-start')?.value).toBe('07:00'));
  expect(field('schedule-1-end').value).toBe('22:00');
  expect(field('schedule-2-start')).toBeNull();
});

test('schedule with no worked days offers no proposals', async () => {
  answer(recorded('schedule-10').raw[0]!, 'Name as written: Jo');
  await act(() => render(h(SchedulePhoto, {}), root));
  await picture();
  await click('s06.read');
  await vi.waitFor(() => expect(root.textContent).toContain(t('s06.missed')));
  expect(root.querySelector('#schedule-0-start')).toBeNull();
});

test('an implausible schedule span asks for both times', async () => {
  const day = 'Mon 10/12';
  answer(recounted('schedule-08').raw[0]!, 'Name as written: Jo');
  await act(() => render(h(SchedulePhoto, {}), root));
  await picture();
  await click('s06.read');
  await vi.waitFor(() => expect(root.textContent).toContain(t('s06.enter_times', { day })));
  expect(field('schedule-0-start').value).toBe('');
  expect(field('schedule-0-end').value).toBe('');
  await click('s06.confirm');
  expect((await hoursRepo().read()).records).toHaveLength(0);
});

test('a malformed second shift sends the whole read to manual entry', async () => {
  const row = recounted('shift-08');
  answer(row.raw[0]!, row.args.line!);
  await act(() => render(h(AddShift, {}), root));
  await enter('shift-line', row.args.line!);
  await click('s04.read');
  await vi.waitFor(() => expect(root.textContent).toContain(t('s04.could_not_read')));
  expect(field('add-shift-0-start').value).toBe('');
  expect(field('add-shift-0-end').value).toBe('');
});
