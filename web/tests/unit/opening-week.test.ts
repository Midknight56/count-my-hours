import { describe, expect, it } from 'vitest';
import { resolveDayRef } from '@shared/logic/dayRef';
import { openingWeek } from '../../src/logic/openingWeek';

const weekOf = (date: string) => resolveDayRef('monday', date)!;
const november = ['2026-11-02', '2026-11-03', '2026-11-09', '2026-11-10'];

describe('the week Week opens on', () => {
  it('shows the November shifts to someone opening it in December', () => {
    expect(openingWeek('2026-12-03', november, weekOf)).toBe('2026-11-09');
  });
  it('stays on this week when this week has a shift', () => {
    expect(openingWeek('2026-12-03', [...november, '2026-12-01'], weekOf)).toBe('2026-11-30');
  });
  it('stays on this week with no shifts or only future ones', () => {
    expect(openingWeek('2026-12-03', [], weekOf)).toBe('2026-11-30');
    expect(openingWeek('2026-12-03', ['2026-12-20'], weekOf)).toBe('2026-11-30');
  });
});
