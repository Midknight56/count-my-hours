import { number, time, type FeatureSpec } from '@kit';
import shift from '@shared/prompts/f1_shift.txt?raw';
import schedule from '@shared/prompts/f2_schedule_device.txt?raw';
import stub from '@shared/prompts/f3_stub.txt?raw';
import rules from '@shared/prompts/f4_rules.txt?raw';
import note from '@shared/prompts/f5_note.txt?raw';
import { checkSchedule, type ScheduleAnswer } from '@shared/logic/scheduleCheck';

export type { FeatureSpec };

export const prompts = { shift, schedule, stub, rules, note };
export const scheduleExample = JSON.parse(schedule.split('Example answer: ')[1]!.split('\n')[0]!) as ScheduleAnswer;
const checkedExample = checkSchedule(scheduleExample);

export function isScheduleExample(rows: ReturnType<typeof checkSchedule>): boolean {
  return rows.length === checkedExample.length && checkedExample.every((sample) =>
    rows.some((row) => row.day === sample.day && row.start === sample.start && row.end === sample.end));
}
// A device read should return the manual fields promptly if the model stalls.
export const shiftReader = {
  id: 'f1_shift', mode: 'PREFER_ON_DEVICE', modelListKey: 'cloud_models_light', output: 'json',
  schemaId: 'ai/f1_shift.schema.json', deviceTimeoutMs: 20_000,
  deviceSalvage: true,
  deviceRetype: (path, text) => {
    if (!/^\/shifts\/\d+\/(start|end)$/.test(path)) return;
    if (path.endsWith('/start') && /^24:?00$/.test(text.trim())) return;
    return time(text);
  },
} satisfies FeatureSpec;

const stubValue: NonNullable<FeatureSpec['deviceRetype']> = (path, text) => {
  switch (path) {
    case '/regular_hours/value':
    case '/overtime_hours/value': return number(text, ['h', 'hr', 'hrs', 'hour', 'hours']);
    case '/rate/value':
      // A currency prefix and an hourly suffix describe the same rate.
      return number(text.trim().replace(/^(\$[\d,.]+)\s*(?:\/\s*(?:h|hr|hrs|hour)|per hour)$/i, '$1'), ['$']);
    case '/gross/value': return number(text, ['$']);
  }
};

export const features: FeatureSpec[] = [
  shiftReader,
  { id: 'f2_schedule', mode: 'ONLY_ON_DEVICE', deviceOnly: true, expectedInputs: ['text', 'image'],
    modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f2_schedule.schema.json', deviceSalvage: true,
    deviceRetype: (path, text) => /^\/days\/\d+\/(start|end)$/.test(path) && /^(?:[01]\d|2[0-3])\d{2}$/.test(text.trim())
      ? time(text) : undefined },
  { id: 'f3_stub', mode: 'ONLY_ON_DEVICE', deviceOnly: true, expectedInputs: ['text', 'image'],
    modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f3_stub.schema.json',
    deviceSalvage: true, deviceRetype: stubValue },
  { id: 'f4_rules', mode: 'ONLY_IN_CLOUD', modelListKey: 'cloud_models_heavy', output: 'json', schemaId: 'ai/f4_rules.schema.json' },
  { id: 'f5_note', mode: 'PREFER_IN_CLOUD', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f5_note.schema.json' },
];

export const modelTest: FeatureSpec = {
  id: 'model_test',
  mode: 'ONLY_ON_DEVICE',
  modelListKey: 'cloud_models_light',
  output: 'text',
};
