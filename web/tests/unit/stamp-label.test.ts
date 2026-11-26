// The live app showed "Entered at: Nov 26, 2:17 AM" at 10:17 PM on Nov 25: the stored stamp is UTC and was printed as is.
import { afterAll, describe, expect, it } from 'vitest';
import { stampLabel } from '../../src/logic/hoursDates';

const was = process.env.TZ;
afterAll(() => { if (was === undefined) delete process.env.TZ; else process.env.TZ = was; });

describe('the time something was entered', () => {
  it('is shown in the device zone', () => {
    process.env.TZ = 'America/Halifax';
    expect(stampLabel('2026-11-26T02:17:00.000Z')).toBe('Nov 25, 10:17 PM');
    process.env.TZ = 'Asia/Tokyo';
    expect(stampLabel('2026-11-26T02:17:00.000Z')).toBe('Nov 26, 11:17 AM');
  });

  it('keeps the wall time of a stamp that carries its own offset', () => {
    process.env.TZ = 'Asia/Tokyo';
    expect(stampLabel('2026-11-02T09:00:00-05:00')).toBe('Nov 2, 9:00 AM');
  });
});
