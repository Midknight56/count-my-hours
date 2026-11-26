import { readFileSync, readdirSync } from 'node:fs';
import Ajv2020 from 'ajv/dist/2020.js';
import addFormats from 'ajv-formats';
import { describe, expect, it } from 'vitest';
import strings from './tables/strings.domain.en.json';
import privateFields from './tables/device_only.json';
import events from './tables/events.domain.json';
import preset from './rules/us-federal.json';
import record from './fixtures/logic/record.json';

const read = (path: string) => readFileSync(new URL(path, import.meta.url), 'utf8');
const json = (path: string): unknown => JSON.parse(read(path));
const fileNames = (dir: string) => readdirSync(new URL(dir, import.meta.url)).filter((name) => name.endsWith('.json')).sort();
const features = ['f1_shift', 'f2_schedule', 'f3_stub', 'f4_rules', 'f5_note'];
const records = ['workspace_fields', 'shift', 'stub', 'card', 'revision'];
const models = features.map((feature) => `ai/${feature}.schema.json`);
const domainSchemas = ['domain_enums.json', ...records.map((name) => `${name}.schema.json`), ...models];
const ajv = new Ajv2020({ strict: true, allErrors: true });
addFormats(ajv);
for (const path of domainSchemas) ajv.addSchema(json(`./schemas/${path}`) as object);

const ref = ($ref: string) => ({ $ref });
const list = (items: object) => ({ type: 'array', items });
const object = (properties: Record<string, object>, required = Object.keys(properties)) =>
  ({ type: 'object', additionalProperties: false, properties, required });
const either = (...anyOf: object[]) => ({ anyOf });
const nullable = (value: object) => either(value, { type: 'null' });
const text = { type: 'string' };
const int = { type: 'integer' };
const nonNegative = { ...int, minimum: 0 };
const bool = { type: 'boolean' };
const date = ref('domain_enums.json#/$defs/date');
const timestamp = ref('domain_enums.json#/$defs/timestamp');
const clockTime = ref('domain_enums.json#/$defs/time');
const shiftTimestamp = ref('domain_enums.json#/$defs/shift_timestamp');
const timedShift = { start: shiftTimestamp, end: shiftTimestamp, unpaid_break_min: nonNegative };
const proposal = object({ date, ...timedShift });
const work = object({ date, start: clockTime, end: clockTime });
const pay = { logged_minutes: nonNegative, regular_minutes: nonNegative, overtime_minutes: nonNegative };
const week = object({ start: date, ...pay });
const dateRange = object({ start: date, end: date });
const note = ref(models[4]);
const suppliedSlots = object({
  NAME: text, EMPLOYER: text, PERIOD: text, HOURS_LOGGED: text, HOURS_PAID: text, GAP_HOURS: text, GAP_MONEY: text,
});

const aiFixtures: Record<string, object> = {
  'f1_lines.json': object({ cases: { ...list(object({
    name: text, line: text, today: date, zone: text, answer: ref(models[0]), expected: nullable(list(proposal)),
  })), minItems: 41, maxItems: 41 } }),
  'f3_stubs.json': object({ cases: { ...list(object({
    name: text, text, answer: ref(models[2]),
    expected: object({
      period_start: nullable(object({ value: date, quote: text })),
      period_end: nullable(object({ value: date, quote: text })),
      regular_minutes: nullable(object({ value: nonNegative, quote: text })),
      overtime_minutes: nullable(object({ value: nonNegative, quote: text })),
      rate_cents: nullable(object({ value: nonNegative, quote: text })),
      gross_cents: nullable(object({ value: nonNegative, quote: text })),
    }),
  })), minItems: 20, maxItems: 20 } }),
};
for (const result of ['good', 'bad']) {
  aiFixtures[`f2_${result}.json`] = object({
    answer: ref(models[1]), expected: ref(`${models[1]}#/properties/days`),
  });
  aiFixtures[`f4_${result}.json`] = object({
    text, answer: ref(models[3]), expected: ref(`${models[3]}#/properties/cards`),
  });
  aiFixtures[`f5_${result}.json`] = object({ answer: note, expected: bool });
}

const split = object({ shift: object(timedShift), weeks: list(week) });
const logicFixtures: Record<string, object> = {
  'pay.json': object({
    time: list(object({
      name: text, shift: object({ ...timedShift, start: text, end: text }), minutes: nullable(nonNegative),
    })),
    periods: list(object({ name: text, date, kind: ref('domain_enums.json#/$defs/period_kind'), anchor: date, period: dateRange })),
    week_split: split,
    clock_week_split: split,
    overtime: list(object({
      name: text, rule: ref('domain_enums.json#/$defs/ot_rule'), rate_cents: nonNegative, shifts: list(work),
      totals: object({ ...pay, expected_gross_cents: nonNegative }),
    })),
    gap: list(object({
      name: text, logged: nonNegative, expected: nonNegative, paid: nullable(nonNegative),
      overtime: nullable(nonNegative), gross: nullable(nonNegative), verdict: object({
        state: ref('domain_enums.json#/$defs/verdict_state'), gap_minutes: nullable(int),
        gap_money_cents: nullable(int), line: text,
      }, ['state', 'gap_minutes', 'gap_money_cents']),
    })),
    rounding: object({
      shifts: list(work), rounding_min: ref('domain_enums.json#/$defs/rounding_min'),
      exact: object({ logged_minutes: nonNegative, expected_gross_cents: nonNegative }),
      rounded: object({ logged_minutes: nonNegative, expected_gross_cents: nonNegative }),
    }),
    days: list(object({ name: text, ref: text, today: date, date: nullable(date) })),
    note: object({ template: note, digits: note, values: suppliedSlots, filled: note }),
  }),
  'record.json': object({
    shift: object({
      id: text, date, ...timedShift, source: ref('domain_enums.json#/$defs/shift_source'), planned: bool, note: text, struck: bool,
    }),
    entered_at: timestamp, edit: object({ note: text, at: timestamp }), strike_at: timestamp,
    revisions: list(ref('revision.schema.json')), csv: list(text),
  }),
};

describe('domain schemas and fixtures', () => {
  it.each(domainSchemas)('compiles %s under JSON Schema 2020', (path) => {
    expect(ajv.getSchema(path)).toBeTypeOf('function');
  });

  for (const [kind, fixtures] of [['ai', aiFixtures], ['logic', logicFixtures]] as const) {
    it(`lists each ${kind} fixture`, () => {
      expect(fileNames(`./fixtures/${kind}/`).filter((name) => name in fixtures)).toEqual(Object.keys(fixtures).sort());
    });
    it.each(Object.entries(fixtures))('validates %s', (name, schema) => {
      const validate = ajv.compile(schema);
      expect(validate(json(`./fixtures/${kind}/${name}`)), ajv.errorsText(validate.errors)).toBe(true);
    });
  }
});

const writableRecords = [
  ['workspace_fields', {
    rate: 15, currency: 'USD', period_kind: 'biweekly', period_anchor: '2026-03-01',
    week_start: 1, ot_rule: { kind: 'weekly', threshold_hours: 40, multiplier: 1.5 }, rounding_min: 15,
  }],
  ['shift', { ...record.shift, entered_at: record.entered_at }],
  ['stub', {
    id: 'pay-stub', period_start: '2026-03-01', period_end: '2026-03-14', regular_hours: 32,
    overtime_hours: 0, rate: 15, gross: null, quotes: { regular_hours: 'Regular 32 h' }, side: 'device',
    at: record.entered_at, verdict: { logged_hours: 35.5, paid_hours: 32, gap_hours: 3.5,
      expected_gross: 532.5, gap_money: 52.5, state: 'short' },
  }],
  ['card', { id: 'card', topic: 'pay_stub', quote: 'List hours on the pay stub.', source_name: 'Example page' }],
  ['revision', record.revisions[0]],
] as const;

it.each(writableRecords)('%s only accepts the listed sync fields', (name, sample) => {
  const validate = ajv.getSchema(`${name}.schema.json`)!;
  expect(validate(sample), ajv.errorsText(validate.errors)).toBe(true);
  for (const key of privateFields) expect(validate({ ...sample, [key]: 'device only sample' })).toBe(false);
});

// The shell reads these screen keys when it adds S02 through S12.
const screenKeys = {
  s02: `
    title rate currency period period_weekly period_biweekly period_semimonthly period_monthly
    anchor week_start overtime preset source custom none weekly
    daily threshold multiplier rounding rounding_off rounding_minutes own_name employer_name
    start invalid sunday monday tuesday wednesday thursday friday
    saturday
  `,
  s03: `
    title week_hours period_hours next_payday add_shift check_stub schedule empty
    day_hours previous_week next_week
  `,
  s04: `
    title line example read date start end break
    save manual no_times refused bad_shift no_model cloud_preview send source_rules could_not_read
    cancel
  `,
  s05: `
    title history entered edit delete delete_prompt keep deleted
    logged edited note save date start end break
    no_history
  `,
  s06: `
    title camera name read confirm planned worked edit
    type missed no_model enter_times
  `,
  s07: `
    title add period open match gap empty
  `,
  s08: `
    title photo paste type paste_label period_start period_end regular
    overtime rate gross quote blank check review no_model
  `,
  s09: `
    title short over hours_only match cannot_tell missing weeks
    week regular overtime expected gross logged paid rounding
    rounding_unavailable note
  `,
  s10: `
    title write edit copy share mark_sent sent subject
    body unfilled copied builtin_subject builtin_body
    device_timeout
  `,
  s11: `
    title empty pdf csv save_copy col_id col_date col_start
    col_end col_break col_source col_entered col_planned col_note col_struck col_field
    col_old col_new col_changed source_typed source_picker source_schedule yes no
  `,
  s12: `
    title current source read_date add paste file page
    read queued waiting_cloud no_cards cards overtime breaks minimum_wage pay_stub
    call_in other
  `,
};
// Keys with no screen prefix: the shells read these by name.
const tourKeys = [1, 2, 3].flatMap((card) => [`app.tour.${card}.title`, `app.tour.${card}.line`]);
const shellKeys = ['workspace_name_hint', 'range', 'ledger.shift_rules', ...features.map((name) => `up.feature_${name}`), ...tourKeys];
const prohibitedCopy = /[a-z] - [a-z]|\u2014|â€”/i;

it('lists every domain string and forbids dash separators in domain copy', () => {
  const listed = Object.entries(screenKeys).flatMap(([screen, keys]) =>
    keys.trim().split(/\s+/).map((key) => `${screen}.${key}`)).concat(shellKeys);
  expect(Object.keys(strings).sort()).toEqual(listed.sort());
  for (const word of Object.values(strings)) {
    expect(word.trim()).not.toBe('');
    expect(word).not.toMatch(prohibitedCopy);
  }
});

it.each(features)('ships prompt %s', (name) => {
  const prompt = read(`./prompts/${name}.txt`);
  expect(prompt.trim()).not.toBe('');
  expect(prompt).not.toMatch(prohibitedCopy);
});

it('keeps a single weekly rule with its source quotes, the state case included', () => {
  expect(preset).toHaveLength(1);
  const [rule] = preset;
  expect(rule).toMatchObject({ kind: 'weekly', threshold_hours: 40, multiplier: 1.5, read_date: '2026-11-22' });
  const sources = [rule, ...rule.additional_sources];
  expect(sources.map(({ section }) => section)).toEqual(['When is overtime pay due?', '29 CFR 778.101', 'When is overtime pay due? (state laws)']);
  for (const source of sources) {
    if (source.section !== 'When is overtime pay due? (state laws)') expect(source.quote).toContain('40 hours');
    expect(source.read_date).toBe('2026-11-22');
    expect(new URL(source.url).protocol).toBe('https:');
  }
});

it('lists bounded values for all domain event fields', () => {
  const allowed = either({ const: 'int' }, { ...list(text), minItems: 1, uniqueItems: true });
  const validate = ajv.compile({ type: 'object', minProperties: 1, additionalProperties: { type: 'object', additionalProperties: allowed } });
  expect(validate(events), ajv.errorsText(validate.errors)).toBe(true);
  for (const params of Object.values(events)) {
    for (const key of privateFields) expect(params).not.toHaveProperty(key);
  }
});
