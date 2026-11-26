import { expect, test } from 'vitest';
import { createRouter, type BackendResponse } from '@kit';
import sweep from '@shared/fixtures/ai/device-read-sweep.json';
import recount from '@shared/fixtures/ai/phone-recount.json';
import { checkSchedule, type ScheduleAnswer } from '@shared/logic/scheduleCheck';
import { checkShiftLine, type ShiftAnswer } from '@shared/logic/shiftCheck';
import { checkStub, type StubAnswer } from '@shared/logic/stubCheck';
import { features, prompts } from '../../src/ai/features';
import { schemaGuard } from '../../src/data/schemas';
import { shiftFromFields } from '../../src/logic/addShift';

type SweepInput = { read: string; args: { text?: string; line?: string; date?: string; zone?: string } };

function featureId(read: string) {
  if (read === 'shift') return 'f1_shift';
  if (read === 'schedule') return 'f2_schedule';
  return 'f3_stub';
}

function replay(row: SweepInput, text: string, source: BackendResponse['source']) {
  const feature = features.find(({ id }) => id === featureId(row.read))!;
  const reply = async () => ({ text, source });
  const router = createRouter({
    features: [{ ...feature, deviceOnly: false }],
    guard: schemaGuard,
    backend: { model: () => ({ generate: reply, stream: reply }), initializeDeviceModel: async () => {} },
    gate: { current: () => ({ kind: 'available' }), refresh: async () => ({ kind: 'available' }),
      get: async () => ({ kind: 'available' }), check: async () => ({ kind: 'available' }), subscribe: () => () => {} },
    config: { cloudEnabled: () => true, modelList: () => ['test'], string: () => '', number: () => 0, bool: () => false,
      userCloudSwitch: () => true, setUserCloudSwitch: () => {}, fetch: async () => false },
  });
  const prompt = row.args.text ? prompts.stub + '\n\n' + row.args.text : '';
  return router.runChecked<StubAnswer | ScheduleAnswer | ShiftAnswer>(feature.id, { prompt }, {
    opts: { mode: source === 'cloud' ? 'ONLY_IN_CLOUD' : 'ONLY_ON_DEVICE' },
  });
}

function values(row: SweepInput, value: StubAnswer | ScheduleAnswer | ShiftAnswer) {
  if (row.read === 'shift') {
    const shifts = checkShiftLine(row.args.line!, value as ShiftAnswer, row.args.date!, row.args.zone!);
    return shifts?.map(({ date, start, end, unpaid_break_min }) => [date, start.slice(0, 16), end.slice(0, 16), unpaid_break_min]) ?? null;
  }
  if (row.read === 'schedule') return checkSchedule(value as ScheduleAnswer, true).map(({ day, start, end }) => [day, start, end]);
  return Object.values(checkStub(value as StubAnswer, row.args.text, true)).map((field) => field?.value ?? null);
}

test.each(sweep.cases)('$id replays the recorded phone replies', async (row) => {
  const result = await replay(row, row.raw[0]!, 'device');
  expect(result.ok ? values(row, result.value!) : row.read === 'schedule' ? [] : null).toEqual(row.expected);
});

test.each(recount.cases)('phone recount: $id', async (row) => {
  for (const raw of row.raw) {
    const result = await replay(row, raw, 'device');
    expect(result.ok ? values(row, result.value!) : row.read === 'schedule' ? [] : null).toEqual(row.expected);
  }
});

test.each(sweep.cases.filter(({ read }) => read !== 'schedule'))('$id replays the recorded retry', async (row) => {
  const result = await replay(row, row.raw[1]!, 'device');
  expect(result.ok ? values(row, result.value!) : null).toEqual(row.expected);
});

test.each(['cmh-stub-03', 'cmh-stubphoto-01', 'cmh-schedule-06', 'cmh-shift-07'])('%s still rejects the same cloud reply', async (id) => {
  const row = sweep.cases.find((sample) => sample.id === id)!;
  expect(await replay(row, row.raw[0]!, 'cloud')).toMatchObject({ ok: false, reason: 'schema' });
});

test('old schedule retry already reads compact times', async () => {
  const row = sweep.cases.find(({ id }) => id === 'cmh-schedule-06')!;
  const result = await replay(row, row.raw[1]!, 'device');
  expect(result.ok && values(row, result.value!)).toEqual(row.expected);
});

test('stub strings need matching units, single values and a clear date', async () => {
  const row = sweep.cases.find(({ id }) => id === 'cmh-stub-03')!;
  const source = 'Pay period 1/10/2026 (October 1, 2026) to 14/10/2026\nRegular 3 hrs\nOT 15 minutes\nRate $18.50/hr\nGross $50-70';
  const text = JSON.stringify({
    period_start: { value: '1/10/2026', quote: 'Pay period 1/10/2026' },
    period_end: { value: '14/10/2026', quote: '14/10/2026' },
    regular_hours: { value: '3 hrs', quote: 'Regular 3 hrs' },
    overtime_hours: { value: '15 minutes', quote: 'OT 15 minutes' },
    rate: { value: '$18.50/hr', quote: 'Rate $18.50/hr' },
    gross: { value: '$50-70', quote: 'Gross $50-70' },
    unknown: 'drop this key',
  });
  const input = { ...row, args: { text: source } };
  const result = await replay(input, text, 'device');
  expect(result.ok && values(input, result.value!)).toEqual(['2026-10-01', '2026-10-14', 180, null, 1850, null]);
  expect(result.ok && result.leftOut?.map(({ path }) => path)).toEqual(['/overtime_hours', '/gross', '/unknown']);
});

test('explicit schedule times save an overnight shift', async () => {
  const row = sweep.cases.find(({ id }) => id === 'cmh-schedule-06')!;
  const text = JSON.stringify({ days: [{ day: '12 Oct', start: '22:00', end: '06:00' }] });
  const result = await replay(row, text, 'device');
  expect(result.ok).toBe(true);
  if (!result.ok) return;
  const day = checkSchedule(result.value as ScheduleAnswer, true)[0]!;
  const shift = shiftFromFields('2026-10-12', day.start, day.end, 0, 'America/Halifax');
  expect([shift?.start.slice(0, 16), shift?.end.slice(0, 16)]).toEqual(['2026-10-12T22:00', '2026-10-13T06:00']);
});

test('an omitted stub field is blank only on device', async () => {
  const row = sweep.cases.find(({ id }) => id === 'cmh-stub-03')!;
  const raw = JSON.stringify({ gross: { value: '$740.00', quote: 'Total earnings $740.00' } });
  const device = await replay(row, raw, 'device');
  expect(device.ok && values(row, device.value!)).toEqual([null, null, null, null, null, 74000]);
  expect(device.ok && device.leftOut).toHaveLength(5);
  expect(await replay(row, raw, 'cloud')).toMatchObject({ ok: false, reason: 'schema' });
});
