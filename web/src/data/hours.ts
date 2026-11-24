import { addShift, editShift, strikeShift, type Revision, type Shift, type ShiftRecord } from '@shared/logic/record';
import type { DeviceOnlyText, RuleAnswer } from '@shared/logic/ruleCheck';
import type { OvertimeRule } from '@shared/logic/overtime';
import type { PeriodKind } from '@shared/logic/periods';
import type { RoundingMinutes } from '@shared/logic/time';
import type { StubAnswer } from '@shared/logic/stubCheck';
import { createRepo, workspacePath, type Repo, type Workspace } from './repo';
import { writeTables } from './journal';
import type { OwnerStore, Tx } from './ownerStore';

export type HoursWorkspace = Workspace & {
  rate: number;
  currency: string;
  period_kind: PeriodKind;
  period_anchor: string;
  week_start: number;
  ot_rule: OvertimeRule;
  rounding_min: RoundingMinutes;
} & DeviceOnlyText;

export type StubFields = { [K in keyof StubAnswer]: NonNullable<StubAnswer[K]>['value'] | null };
export type StubVerdict = {
  logged_hours: number;
  paid_hours: number | null;
  gap_hours: number | null;
  expected_gross: number;
  gap_money: number | null;
  state: 'match' | 'short' | 'over' | 'cannot_tell';
};
export type Stub = StubFields & {
  id: string;
  quotes: Partial<Record<keyof StubFields, string>>;
  side: 'device' | 'typed';
  at: string;
  verdict: StubVerdict;
};
export type Card = RuleAnswer['cards'][number] & { id: string; source_name: string };
type CardSource = 'device' | 'cloud';
// Which side read a card is a device setting, so it lives in meta, not in the private table the send check reads.
const cardSourceKey = (path: string) => 'card-source:' + path;

type Row = Shift | Revision | Stub | Card;

export async function deviceSources(store: OwnerStore, workspace: Workspace): Promise<DeviceOnlyText[]> {
  const prefix = workspacePath(workspace.id) + '/';
  const records = await store.all<DeviceOnlyText>('records');
  return records.filter(({ key }) => key.startsWith(prefix)).map(({ value }) => value);
}

function readHours(root: string, rows: Array<{ key: string; value: Row }>) {
  const revisions = new Map<string, Revision[]>();
  const shifts: Shift[] = [];
  const stubs: Stub[] = [];
  const cards: Card[] = [];
  for (const { key, value } of rows) {
    if (!key.startsWith(root + '/')) continue;
    const [collection, shiftId, child] = key.slice(root.length + 1).split('/');
    if (collection === 'shifts' && !child) shifts.push(value as Shift);
    if (collection === 'shifts' && child === 'revisions') {
      const list = revisions.get(shiftId) ?? [];
      list.push(value as Revision);
      revisions.set(shiftId, list);
    }
    if (collection === 'stubs' && !child) stubs.push(value as Stub);
    if (collection === 'cards' && !child) cards.push(value as Card);
  }
  return {
    records: shifts.sort((a, b) => b.start.localeCompare(a.start)).map((shift): ShiftRecord => ({
      shift, revisions: (revisions.get(shift.id) ?? []).sort((a, b) => Date.parse(a.at) - Date.parse(b.at)),
    })),
    stubs: stubs.sort((a, b) => b.at.localeCompare(a.at)),
    cards,
  };
}

export function createHours(repo: Repo, store: OwnerStore, now = () => new Date().toISOString(), onWrite?: () => void) {
  function root() {
    const workspace = repo.snap().workspace;
    if (!workspace) throw new Error('Workspace required');
    return workspacePath(workspace.id);
  }
  const read = async () => {
    const base = root();
    const data = readHours(base, await store.all<Row>('records'));
    const cards = await Promise.all(data.cards.map(async (card) => ({
      ...card,
      readSource: await store.get<CardSource>('meta', cardSourceKey(base + '/cards/' + card.id)),
    })));
    return { ...data, cards };
  };

  // Scope shell writes to one transaction so a shift and its history commit together.
  async function batch<T>(fn: (put: Repo['putDomainRecord'], tx: Tx, base: string) => Promise<T>) {
    const base = root();
    const result = await store.tx([...writeTables, 'private'], async (tx) => {
      const scoped = createRepo({
        store: {
          ...store,
          tx: async (_tables, run) => run(tx),
          all: async <V>(table: Parameters<OwnerStore['all']>[0]) =>
            Promise.all((await tx.keys(table)).map(async (key) => ({ key, value: (await tx.get<V>(table, key))! }))),
        },
      });
      return fn(scoped.putDomainRecord, tx, base);
    });
    await repo.load();
    onWrite?.();
    return result;
  }

  async function changeShift(id: string, change: (record: ShiftRecord) => ShiftRecord) {
    await batch(async (put, tx, base) => {
      const path = base + '/shifts/' + id;
      const shift = await tx.get<Shift>('records', path);
      if (!shift || shift.struck) return;
      const changed = change({ shift, revisions: [] });
      if (!changed.revisions.length) return;
      await put(path, { ...changed.shift });
      for (const revision of changed.revisions) {
        await put(path + '/revisions/' + revision.id, { ...revision });
      }
    });
  }

  return {
    read,
    async addShift(input: Omit<Shift, 'id' | 'entered_at'>) {
      return (await this.addShifts([input]))[0];
    },
    async addShifts(inputs: Array<Omit<Shift, 'id' | 'entered_at'>>) {
      const stamp = now();
      const shifts = inputs.map((input) => addShift({ ...input, id: crypto.randomUUID() }, stamp).shift);
      await batch(async (put, _tx, base) => {
        for (const shift of shifts) await put(base + '/shifts/' + shift.id, { ...shift });
      });
      return shifts;
    },
    editShift(id: string, patch: Partial<Shift>) {
      const ids = Object.keys(patch).map(() => crypto.randomUUID());
      return changeShift(id, (record) => editShift(record, patch, now(), ids));
    },
    strikeShift(id: string) {
      return changeShift(id, (record) => strikeShift(record, now(), crypto.randomUUID()));
    },
    async putStub(stub: Stub, local: Pick<DeviceOnlyText, 'stub_text' | 'stub_picture'>) {
      await batch(async (put, tx, base) => {
        await put(base + '/stubs/' + stub.id, { ...stub, quotes: {}, ...local });
        const quotes = Object.fromEntries(Object.entries(stub.quotes).filter(([, value]) => value !== undefined));
        if (Object.keys(quotes).length) tx.put('private', 'stub-quotes:' + stub.id, quotes);
      });
    },
    async putCards(cards: Array<Omit<Card, 'id'>>, ids: string[] = cards.map(() => crypto.randomUUID()), source?: CardSource) {
      await batch(async (put, tx, base) => {
        for (const [index, card] of cards.entries()) {
          const id = ids[index];
          const path = base + '/cards/' + id;
          if (await tx.get('records', path)) continue;
          await put(path, { ...card, id });
          if (source) tx.put('meta', cardSourceKey(path), source);
        }
      });
    },
  };
}
