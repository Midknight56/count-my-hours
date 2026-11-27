// @vitest-environment happy-dom
import { h, render } from 'preact';
import { act } from 'preact/test-utils';
import { afterAll, beforeAll, expect, test, vi } from 'vitest';
import { HybridError, type CallInput } from '@kit';
import notes from '@shared/fixtures/phone-bank/paynote.json';
import schedules from '@shared/fixtures/phone-bank/schedule.json';
import shifts from '@shared/fixtures/phone-bank/shift.json';
import stubs from '@shared/fixtures/phone-bank/stub.json';
import stubPhotos from '@shared/fixtures/phone-bank/stubphoto.json';
import workspaceFields from '@shared/fixtures/workspace_fields.sample.json';
import { app, start } from '../../../src/app/core';
import { t } from '../../../src/app/strings';
import { readShift } from '../../../src/logic/addShift';
import { writeNote } from '../../../src/logic/payrollNote';
import { readPaycheck } from '../../../src/logic/readPaycheck';
import { stubKeys } from '../../../src/logic/stub';
import { SchedulePhoto } from '../../../src/screens/S06SchedulePhoto';

const photo = { mimeType: 'image/png', bytes: 1, base64: 'AA==' };
const root = document.createElement('main');

type PhoneInput = { line?: string; date?: string; zone?: string; text?: string; name?: string; kind?: string; picture?: string };
type PhoneCase = { id: string; input: PhoneInput; replies: number[]; expect: unknown };
type PhoneBank = { answers: Record<string, string[]>; cases: PhoneCase[] };
const bank: Record<string, PhoneBank> = { paynote: notes, schedule: schedules, shift: shifts, stub: stubs, stubphoto: stubPhotos };
let replies: string[];
let calls: Array<{ mode: string; photo: boolean }>;

beforeAll(async () => {
  history.replaceState(null, '', '/?fake=1&device=available&offline=1&cloud=0');
  document.body.append(root);
  await start();
  await app.repo.createWorkspace({ ...workspaceFields, name: 'Sweep' });
  vi.spyOn(app.demo!, 'model').mockImplementation(({ mode }) => {
    const generate = async (input: CallInput) => {
      const raw = replies[calls.length];
      calls.push({ mode, photo: Boolean(input.attachments?.length) });
      if (raw === undefined) throw new HybridError('bad_output', 'No more recorded replies');
      return { text: raw, source: 'device' as const };
    };
    return { generate, async stream(input, onChunk) {
      const reply = await generate(input);
      onChunk(reply.text, reply.source);
      return reply;
    } };
  });
});

afterAll(() => {
  vi.restoreAllMocks();
  vi.useRealTimers();
  app.hybrid.queue.stop();
  root.remove();
});

async function schedule(name: string, today: string) {
  const field = (id: string) => root.querySelector<HTMLInputElement>('#' + id)!;
  vi.setSystemTime(new Date(today + 'T12:00:00'));
  await act(() => render(h(SchedulePhoto, {}), root));
  try {
    await act(() => {
      const input = field('schedule-name');
      input.value = name;
      input.dispatchEvent(new Event('input', { bubbles: true }));
      const picker = root.querySelector<HTMLInputElement>('input[type=file]')!;
      Object.defineProperty(picker, 'files', { value: [new File(['x'], 'test.png', { type: 'image/png' })] });
      picker.dispatchEvent(new Event('change', { bubbles: true }));
    });
    const readButton = [...root.querySelectorAll('button')].find((button) => button.textContent === t('s06.read'))!;
    expect(readButton.disabled).toBe(false);
    await act(() => readButton.click());
    await vi.waitFor(() => expect(
      field('schedule-0-date') || root.querySelector('[role=status]')?.textContent === t('s06.missed'),
    ).toBeTruthy());
    return [...root.querySelectorAll<HTMLInputElement>('input[id^=schedule-][id$=-date]')].map((date, i) => {
      const prefix = 'schedule-' + i;
      const hint = date.closest('form')?.querySelector('p.small.flush')?.textContent;
      return { date: date.value, start: field(prefix + '-start').value,
        end: field(prefix + '-end').value, ...(hint ? { hint } : {}) };
    });
  } finally {
    await act(() => render(null, root));
    vi.useRealTimers();
  }
}

async function read(readName: string, input: PhoneInput) {
  if (readName === 'shift') {
    const { shifts } = await readShift(input.line!, input.date!, input.zone!);
    return shifts.length ? shifts : null;
  }
  if (readName === 'schedule') return schedule(input.name!, input.date!);
  if (readName === 'paynote') {
    const { kind } = input;
    if (kind !== 'short' && kind !== 'over') throw new Error('Unknown payroll note kind');
    return writeNote(kind);
  }
  const stub = await readPaycheck(readName === 'stubphoto' ? photo : input.text!);
  return stub ? Object.fromEntries(stubKeys.flatMap((key) => stub.inputs[key] === '' ? [] : [
    [key, {
      value: key.startsWith('period_') ? stub.inputs[key] : Math.round(Number(stub.inputs[key]) * (key.endsWith('_hours') ? 60 : 100)),
      quote: stub.quotes[key],
    }],
  ])) : null;
}

for (const [readName, { answers, cases }] of Object.entries(bank)) {
  test.each(cases.map((row) => ({ ...row, sequence: row.replies.join(',') })))('$id [$sequence]', async (row) => {
    replies = row.replies.map((index) => {
      const raw = answers[row.id]?.[index];
      expect(raw).toBeTypeOf('string');
      return raw!;
    });
    calls = [];
    expect(await read(readName, row.input)).toEqual(row.expect);
    expect(calls).toEqual(Array(calls.length).fill({ mode: 'ONLY_ON_DEVICE', photo: Boolean(row.input.picture) }));
    if (replies.length) {
      expect(calls.length).toBeGreaterThan(0);
      expect(calls.length).toBeLessThanOrEqual(replies.length + 1);
    } else {
      expect(calls).toHaveLength(0);
    }
  });
}
