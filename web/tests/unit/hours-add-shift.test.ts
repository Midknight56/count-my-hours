import { afterEach, expect, it } from 'vitest';
import lines from '@shared/fixtures/ai/f1_lines.json';
import type { Shift } from '@shared/logic/record';
import { boot, stop } from './app/boot';

const modules = import.meta.glob<{
  readShift: (line: string, today: string, zone: string) => Promise<{
    kind: 'proposal' | 'pickers'; shifts: Array<Partial<Shift>>;
  }>;
}>('../../src/logic/addShift.ts');

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

it.each(['half hour lunch', 'saturday', 'no times', 'invented', 'no model'])(
  'handles %s through the S04 reader', async (scenario) => {
    const load = modules['../../src/logic/addShift.ts'];
    expect(load, 'S04 shift reader is missing').toBeTypeOf('function');
    const { readShift } = await load!();
    const available = scenario !== 'no model';
    core = await boot(available ? '&device=available' : '&device=unavailable');
    const sample = lines.cases[0]!;
    const answer = structuredClone(sample.answer);
    let line = 'Started at 9 and finished at 5:30, half hour lunch';
    if (scenario === 'saturday') {
      line = 'Saturday: ' + line;
      answer.shifts[0]!.day_ref = 'Saturday';
    }
    if (scenario === 'no times') {
      line = 'Worked a long shift';
      answer.shifts = [];
    }
    if (scenario === 'invented') answer.shifts[0]!.start = '08:00';
    core.app.demo!.scripts.push({ match: line, steps: [{ text: JSON.stringify(answer) }] });
    const result = await readShift(line, sample.today, sample.zone);
    if (scenario === 'half hour lunch') expect(result).toMatchObject({ kind: 'proposal', shifts: sample.expected });
    else if (scenario === 'saturday') expect(result).toMatchObject({ kind: 'proposal', shifts: [{ date: '2026-03-07' }] });
    else expect(result).toMatchObject({ kind: 'pickers', shifts: [] });
    expect(core.app.demo!.calls.map(({ source }) => source)).toEqual(available ? ['device'] : []);
  },
);
