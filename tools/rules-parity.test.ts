import { readFileSync } from 'node:fs';
import { expect, it } from 'vitest';
import deviceOnly from '../shared/tables/device_only.json';

type EnumValue = string | number;
type Schema = {
  required?: string[];
  properties?: Record<string, Schema>;
  $ref?: string;
  enum?: EnumValue[];
  const?: EnumValue;
  oneOf?: Schema[];
  anyOf?: Schema[];
};

function readJson<T>(path: string): T {
  return JSON.parse(readFileSync(new URL('../shared/schemas/' + path, import.meta.url), 'utf8'));
}

const rules = readFileSync(new URL('../firebase/firestore.rules', import.meta.url), 'utf8');
const definitions = readJson<{ $defs: Record<string, Schema> }>('domain_enums.json').$defs;
const schemas = {
  validWorkspace: readJson<Schema>('workspace_fields.schema.json'),
  validShift: readJson<Schema>('shift.schema.json'),
  validStub: readJson<Schema>('stub.schema.json'),
  validCard: readJson<Schema>('card.schema.json'),
  validRevision: readJson<Schema>('revision.schema.json'),
};
const fields = (names: string[] = []) => names.filter((name) => !deviceOnly.includes(name)).sort();

function validators(text: string) {
  return new Map([...text.matchAll(/^    function (\w+)\(d\) \{\n([\s\S]*?)\n    \}/gm)]
    .map(([, name, body]) => [name, body]));
}

function literals(list = ''): EnumValue[] {
  return [...list.matchAll(/'([^']*)'|(-?\d+)/g)].map(([, word, number]) => word ?? Number(number)).sort();
}

function keyChecks(text: string) {
  const bodies = validators(text);
  const rulesKeys = (name: string, check: 'exact' | 'only' | 'required' = 'exact') => {
    const pattern = {
      exact: /keysExact\(d, \[([^\]]*)\]\)/,
      only: /d\.keys\(\)\.hasOnly\(\[([^\]]*)\]\)/,
      required: /d\.keys\(\)\.hasAll\(\[([^\]]*)\]\)/,
    }[check];
    return literals(bodies.get(name)?.match(pattern)?.[1]);
  };
  const workspace = readJson<Schema>('workspace.schema.json');
  const job = readJson<Schema>('job.schema.json');
  const stub = schemas.validStub.properties!;
  const overtime = definitions.ot_rule.oneOf!;
  const expected: Array<[string, EnumValue[], string[]]> = [
    ...Object.entries(schemas).map(([name, schema]): [string, EnumValue[], string[]] => {
      const required = name === 'validWorkspace' ? [...workspace.required!, ...schema.required!] : schema.required;
      return [name, rulesKeys(name), fields(required)];
    }),
    ['validJob', rulesKeys('validJob'), fields(job.required)],
    ['validQuotes', rulesKeys('validQuotes', 'only'), fields(Object.keys(stub.quotes.properties!))],
    ['validVerdict', rulesKeys('validVerdict'), fields(stub.verdict.required)],
    ['validOvertime allowed', rulesKeys('validOvertime', 'only'), fields(Object.keys(overtime[0].properties!))],
    ['validOvertime required for weekly and daily', rulesKeys('validOvertime', 'required'),
      fields(overtime[1].required!.filter((key) => key !== 'kind'))],
  ];
  return expected.filter(([, actual, expected]) => JSON.stringify(actual) !== JSON.stringify(expected))
    .map(([name, actual, expected]) => name + ': [' + actual + '] should be [' + expected + ']');
}

function enumFields(schema: Schema, prefix = ''): Array<[string, EnumValue[]]> {
  if (schema.$ref) {
    const [file, pointer] = schema.$ref.split('#/$defs/');
    if (file !== 'domain_enums.json' || !definitions[pointer]) throw new Error('Unknown reference: ' + schema.$ref);
    return enumFields(definitions[pointer], prefix);
  }
  if (schema.enum) return [[prefix, schema.enum]];
  if (schema.const !== undefined) return [[prefix, [schema.const]]];
  return [
    ...(schema.oneOf ?? schema.anyOf ?? []).flatMap((part) => enumFields(part, prefix)),
    ...Object.entries(schema.properties ?? {}).flatMap(([key, part]) =>
      enumFields(part, prefix ? prefix + '.' + key : key)),
  ];
}

function enumChecks(text: string) {
  const bodies = validators(text);
  const mismatches: string[] = [];
  for (const [validator, schema] of Object.entries(schemas)) {
    const expected = new Map<string, EnumValue[]>();
    for (const [path, values] of enumFields(schema)) {
      expected.set(path, [...(expected.get(path) ?? []), ...values]);
    }
    for (const [path, values] of expected) {
      const [parent, child] = path.split('.');
      const nested = { ot_rule: 'validOvertime', verdict: 'validVerdict' };
      const body = bodies.get(child ? nested[parent as keyof typeof nested] : validator) ?? '';
      const field = child ?? parent;
      const lists = [...body.matchAll(/\bd\.(\w+)\s+in\s+\[([^\]]*)\]/g)]
        .filter(([, name]) => name === field).flatMap(([, , list]) => literals(list));
      const constants = [...body.matchAll(/\bd\.(\w+)\s*==\s*'([^']*)'/g)]
        .filter(([, name]) => name === field).map(([, , value]) => value);
      const actual = [...lists, ...constants].sort();
      if (JSON.stringify(actual) !== JSON.stringify([...new Set(values)].sort())) {
        mismatches.push(validator + '.' + path + ': [' + actual + '] should be [' + values + ']');
      }
    }
  }
  return mismatches;
}

it('uses the exact schema fields for every cloud record', () => expect(keyChecks(rules)).toEqual([]));
it('uses the schema choices for each field that has a fixed list', () => expect(enumChecks(rules)).toEqual([]));

it('keeps every device-only field out of the rules', () => {
  const words = new Set(rules.match(/\w+/g));
  expect(deviceOnly.filter((name) => words.has(name))).toEqual([]);
});

it('detects a dropped field, a renamed field, and a changed choice', () => {
  expect(keyChecks(rules.replace("'name',", ''))).toHaveLength(1);
  expect(keyChecks(rules.replace("'payload_ref'", "'payload_path'"))[0]).toContain('payload_path');
  expect(enumChecks(rules.replace("'picker'", "'calendar'"))[0]).toContain('validShift.source');
});
