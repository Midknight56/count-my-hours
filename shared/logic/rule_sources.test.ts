import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import preset from '../rules/us-federal.json';
import rounding from '../rules/rounding.json';
import { roundShift } from './time';

const enums = JSON.parse(readFileSync(new URL('../schemas/domain_enums.json', import.meta.url), 'utf8'));
const at = (time: string) => `2026-03-02T${time}:00-05:00`;
const shift = (start: string, end: string) => ({ start: at(start), end: at(end), unpaid_break_min: 0 });

describe('every rule table has a primary source row', () => {
  it('gives each overtime source its HTTP status and read date', () => {
    for (const source of [preset[0], ...preset[0].additional_sources]) {
      expect(source.http_status, source.section).toBe(200);
      expect(source.read_date).toBe('2026-11-22');
    }
  });

  it('names the state case from the same elaws page, word for word', () => {
    const state = preset[0].additional_sources.find(source => source.section === 'When is overtime pay due? (state laws)');
    expect(state).toMatchObject({
      url: 'https://webapps.dol.gov/elaws/faq/esa/flsa/011.htm', http_status: 200, read_date: '2026-11-22',
      quote: 'the employee is entitled to overtime according to the higher standard',
    });
    expect(state!.quote.split(' ').length).toBeLessThan(15);
  });

  it('sources every rounding choice from 29 CFR 785.48(b)', () => {
    expect(rounding.source).toMatchObject({
      section: '29 CFR 785.48(b)', http_status: 200, read_date: '2026-11-22',
      url: 'https://www.ecfr.gov/current/title-29/subtitle-B/chapter-V/subchapter-B/part-785/subpart-C/subject-group-ECFR5d06fd2b1d4d5ae/section-785.48',
    });
    expect(rounding.options.map(option => option.minutes)).toEqual(enums.$defs.rounding_min.enum);
    for (const option of rounding.options) {
      if (option.minutes === 0) expect(option.words).toBeNull();
      else expect(rounding.source.quote).toContain(option.words);
    }
    expect(rounding.direction).toBe('nearest');
  });
});

describe('rounding goldens (to the nearest mark, as 785.48(b) says)', () => {
  it('rounds to the nearest 5 minutes', () => {
    expect(roundShift(shift('09:07', '16:53'), 5)).toMatchObject({ start: at('09:05'), end: at('16:55') });
  });

  it('rounds to the nearest tenth of an hour (6 minutes)', () => {
    expect(roundShift(shift('09:02', '17:04'), 6)).toMatchObject({ start: at('09:00'), end: at('17:06') });
  });

  it('rounds to the nearest quarter hour, with 7 minutes down and 8 minutes up', () => {
    expect(roundShift(shift('09:07', '17:08'), 15)).toMatchObject({ start: at('09:00'), end: at('17:15') });
  });

  it('leaves times as they are at 0', () => {
    expect(roundShift(shift('09:07', '16:53'), 0)).toMatchObject({ start: at('09:07'), end: at('16:53') });
  });
});
