import { expect, test } from 'vitest';
import { checkSchedule } from '@shared/logic/scheduleCheck';
import fixtures from '@shared/fixtures/logic/schedule_clock.json';
import proposals from '@shared/fixtures/logic/schedule_proposals.json';
import { shiftFromFields } from '../../src/logic/addShift';
import { features, prompts } from '../../src/ai/features';
import { schemaGuard } from '../../src/data/schemas';

test('the copied night shift ends the next day', () => {
  const [row] = checkSchedule(proposals.cases[2]!.answer, true);
  const shift = row && shiftFromFields('2026-10-12', row.start, row.end, 0, 'UTC');
  expect(shift?.start.slice(0, 16)).toBe('2026-10-12T22:00');
  expect(shift?.end.slice(0, 16)).toBe('2026-10-13T06:00');
});

test('the phone example and recorded answers fill the device schema', () => {
  const schema = features.find(({ id }) => id === 'f2_schedule')!.schemaId!;
  const example = JSON.parse(prompts.schedule.split('Example answer: ')[1]!.split('\n')[0]!);
  expect(prompts.schedule).toContain('Copy each start and end exactly as written');
  for (const answer of [example, ...[...fixtures.cases, ...proposals.cases].map((row) => row.answer)]) {
    expect(schemaGuard.check(schema, answer).ok).toBe(true);
  }
});
