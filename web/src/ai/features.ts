import type { FeatureSpec } from '@kit';
import shift from '@shared/prompts/f1_shift.txt?raw';
import schedule from '@shared/prompts/f2_schedule.txt?raw';
import stub from '@shared/prompts/f3_stub.txt?raw';
import rules from '@shared/prompts/f4_rules.txt?raw';
import note from '@shared/prompts/f5_note.txt?raw';

export type { FeatureSpec };

export const prompts = { shift, schedule, stub, rules, note };
// A device read should return the manual fields promptly if the model stalls.
export const shiftReader = {
  id: 'f1_shift', mode: 'PREFER_ON_DEVICE', modelListKey: 'cloud_models_light', output: 'json',
  schemaId: 'ai/f1_shift.schema.json', deviceTimeoutMs: 20_000,
} satisfies FeatureSpec;

export const features: FeatureSpec[] = [
  shiftReader,
  { id: 'f2_schedule', mode: 'ONLY_ON_DEVICE', deviceOnly: true, expectedInputs: ['text', 'image'],
    modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f2_schedule.schema.json' },
  { id: 'f3_stub', mode: 'ONLY_ON_DEVICE', deviceOnly: true, expectedInputs: ['text', 'image'],
    modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f3_stub.schema.json' },
  { id: 'f4_rules', mode: 'ONLY_IN_CLOUD', modelListKey: 'cloud_models_heavy', output: 'json', schemaId: 'ai/f4_rules.schema.json' },
  { id: 'f5_note', mode: 'PREFER_IN_CLOUD', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f5_note.schema.json' },
];

export const modelTest: FeatureSpec = {
  id: 'model_test',
  mode: 'ONLY_ON_DEVICE',
  modelListKey: 'cloud_models_light',
  output: 'text',
};
