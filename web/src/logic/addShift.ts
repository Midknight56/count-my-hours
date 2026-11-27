import { cloudBody, cloudPreview, checkShiftLine, type ShiftAnswer } from '@shared/logic/shiftCheck';
import { addDays, weekday } from '@shared/logic/dayRef';
import { localStamp, shiftMinutes } from '@shared/logic/time';
import { readShiftByRules } from '@shared/logic/shiftRules';
import type { DeviceOnlyText } from '@shared/logic/ruleCheck';
import type { Shift } from '@shared/logic/record';
import { app, askUp, cloudOpen } from '../app/core';
import { modelCheckFailed, type AppGateState } from '../app/modelStatus';
import { prompts, shiftReader } from '../ai/features';
import { t } from '../app/strings';
import { deviceSources } from '../data/hours';

type Proposal = Pick<Shift, 'date' | 'start' | 'end' | 'unpaid_break_min'>;
type CloudLine = NonNullable<ReturnType<typeof cloudPreview>>;
export const weekdayKeys = ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday'];
export const zone = () => Intl.DateTimeFormat().resolvedOptions().timeZone;

function inputFor({ line, date, weekday }: CloudLine) {
  return { prompt: prompts.shift.trim().replace(/\{(line|date|weekday)\}/g,
    (_, key: keyof CloudLine) => ({ line, date, weekday })[key]) };
}

const pickers = (reason: string) => ({ kind: 'pickers' as const, shifts: [] as Proposal[], reason, source: 'none' as const });

async function checkedShift(input: CloudLine, zone: string, deviceAnswer: boolean, call: () => Promise<import('@kit').RunResult<ShiftAnswer>>) {
  try {
    const response = await call();
    const shifts = response.value && checkShiftLine(input.line, response.value, input.date, zone, deviceAnswer);
    if (!shifts?.length) return pickers(shifts ? 'no_times' : 'refused');
    return { kind: 'proposal' as const, shifts, source: response.source, reported: response.sourceReported };
  } catch (error) {
    const failure = (error as { kind?: string } | null)?.kind;
    return pickers(failure === 'device_missing' ? 'no_model' : 'refused');
  }
}

export async function readShift(line: string, today: string, zone: string, gate?: AppGateState) {
  const shifts = readShiftByRules(line, today, zone);
  if (shifts) return { kind: 'proposal' as const, shifts, source: 'rules' as const, reported: true };
  if (gate?.kind === 'checking' || app.state?.gate.kind === 'checking') return pickers('no_model');
  // The stored failed check may be old: ask again, and use the phone model when it answers now.
  if (gate && modelCheckFailed(gate) && (await app.hybrid.gate.check(['text'])).kind !== 'available') {
    return pickers('no_model');
  }
  const input = { line, date: today, weekday: t(`s02.${weekdayKeys[weekday(today)]}`) };
  const controller = new AbortController();
  let timer: ReturnType<typeof setTimeout> | undefined;
  const timeout = new Promise<ReturnType<typeof pickers>>((resolve) => {
    timer = setTimeout(() => {
      resolve(pickers('refused'));
      controller.abort();
    }, shiftReader.deviceTimeoutMs);
  });
  try {
    return await Promise.race([timeout, checkedShift(input, zone, true, () =>
      app.hybrid.router.run<ShiftAnswer>(shiftReader.id, inputFor(input), { mode: 'ONLY_ON_DEVICE', signal: controller.signal }))]);
  } finally {
    clearTimeout(timer);
  }
}

export const previewShiftCloud = cloudPreview;

export function readShiftCloud(line: string, today: string, zone: string, data: DeviceOnlyText, approval: CloudLine | null) {
  const body = cloudBody(line, today, data, approval);
  if (!body || !cloudOpen() || !app.state.online) return Promise.resolve(pickers('no_model'));
  return sendShift(body, zone);
}

export async function offerShiftCloud(line: string, today: string, data: DeviceOnlyText) {
  const approval = previewShiftCloud(line, today, data);
  if (!approval || !app.hybrid.config.cloudEnabled() || !app.state.online) return pickers('no_model');
  const workspace = app.repo.snap().workspace;
  const owner = app.store;
  if (workspace && (await deviceSources(owner, workspace)).some((record) => !cloudPreview(approval.line, today, record))) {
    return pickers('no_model');
  }
  if (owner !== app.store) return pickers('no_model');
  const input = inputFor(approval);
  const desc = app.hybrid.router.describe('f1_shift', input, { mode: 'ONLY_IN_CLOUD' });
  const decision = await askUp({ ...desc, canRemember: false });
  if (decision !== 'send' || owner !== app.store) return pickers('no_model');
  return readShiftCloud(line, today, zone(), data, approval);
}

async function sendShift(body: CloudLine, timeZone: string) {
  return checkedShift(body, timeZone, false, () =>
    app.hybrid.router.run<ShiftAnswer>('f1_shift', inputFor(body), { mode: 'ONLY_IN_CLOUD', consentGiven: true }));
}

export function shiftFromFields(date: string, start: string, end: string, unpaid_break_min: number, timeZone: string): Proposal | null {
  if (!date || !start || !end || start === end) return null;
  const first = localStamp(date, start, timeZone);
  const last = localStamp(end < start ? addDays(date, 1) : date, end, timeZone);
  if (!first || !last) return null;
  const shift = { date, start: first, end: last, unpaid_break_min };
  return shiftMinutes(shift) === null ? null : shift;
}
