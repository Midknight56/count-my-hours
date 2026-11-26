import type { LeftOut } from '@kit';

export function leftOutRows(leftOut: readonly LeftOut[] | undefined, list: 'days' | 'shifts') {
  const path = new RegExp(`^/${list}/(\\d+)$`);
  return (leftOut ?? []).flatMap(({ path: pointer, raw }) => {
    const row = path.exec(pointer);
    if (!row) return [];
    const key = list === 'days' ? 'day' : 'day_ref';
    const label = raw && typeof raw === 'object' && key in raw ? (raw as Record<string, unknown>)[key] : null;
    return [{ index: Number(row[1]) + 1, name: typeof label === 'string' ? label.trim() : '' }];
  });
}
