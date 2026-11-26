import { expect, test } from 'vitest';
import { checkSchedule } from '@shared/logic/scheduleCheck';
import { shiftFromFields } from '../../src/logic/addShift';
import { features, prompts } from '../../src/ai/features';
import { schemaGuard } from '../../src/data/schemas';

test('the proposed night shift ends the next day', () => {
  const [row] = checkSchedule({ days: [{ day: '12 Oct', start: '22:00', end: '06:00' }] }, true);
  const shift = row && shiftFromFields('2026-10-12', row.start, row.end, 0, 'UTC');
  expect(shift?.start.slice(0, 16)).toBe('2026-10-12T22:00');
  expect(shift?.end.slice(0, 16)).toBe('2026-10-13T06:00');
});

test('the phone prompt uses the two-day 24-hour example', () => {
  const schema = features.find(({ id }) => id === 'f2_schedule')!.schemaId!;
  const example = JSON.parse(prompts.schedule.split('Example answer: ')[1]!.split('\n')[0]!);
  expect(prompts.schedule).toContain('start and end: 24 hour times.');
  expect(prompts.schedule).toContain('If you cannot find the row, answer {"days":[]}');
  expect(example.days).toHaveLength(2);
  expect(schemaGuard.check(schema, example).ok).toBe(true);
});
