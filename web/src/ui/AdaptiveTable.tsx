import { useLayoutEffect, useRef, useState } from 'preact/hooks';
import { WholeWords } from './parts';

type Cell = { value: string | number; mono?: boolean; bytes?: number };
type Column = { label: string; numeric?: boolean };
type Row = { id: string; feature?: string; cells: Cell[] };

export function AdaptiveTable({ columns, rows, label, ...attrs }: {
  columns?: Column[];
  rows: Row[];
  label?: string;
  'data-ledger'?: boolean;
  'data-up-log'?: boolean;
}) {
  const frame = useRef<HTMLDivElement>(null);
  const table = useRef<HTMLTableElement>(null);
  const [stacked, setStacked] = useState(false);

  useLayoutEffect(() => {
    const outer = frame.current!;
    const grid = table.current!;
    const fit = () => setStacked(grid.offsetWidth > outer.clientWidth);
    const observer = new ResizeObserver(fit);
    observer.observe(outer);
    observer.observe(grid);
    fit();
    return () => observer.disconnect();
  }, []);

  const value = (cell: Cell) => <span class={cell.mono ? 'mono' : undefined} data-bytes={cell.bytes}>
    <WholeWords text={String(cell.value)} />
  </span>;

  return <div class="table-frame" ref={frame}
    role={label ? 'region' : undefined} aria-label={label} tabIndex={label ? 0 : undefined} {...attrs}>
    <table class={`table${stacked ? ' table-measure' : ''}`} ref={table} aria-hidden={stacked || undefined}>
      {columns && <thead><tr>{columns.map((col) => <th scope="col" class={col.numeric ? 'num' : undefined}>
        {value({ value: col.label })}
      </th>)}</tr></thead>}
      <tbody>{rows.map((row) => <tr key={row.id} data-feature={row.feature}>{row.cells.map((cell, index) => {
        if (index === 0) return <th scope="row">{value(cell)}</th>;
        return <td class={columns?.[index]?.numeric ? 'num' : undefined}>{value(cell)}</td>;
      })}</tr>)}</tbody>
    </table>
    {stacked && (columns ? <div class="table-stack" role="table" aria-label={label}>
      <div class="sr-only" role="row">
        {columns.map((col) => <span role="columnheader">{col.label}</span>)}
      </div>
      {rows.map((row) => <div class="table-record" role="row" key={row.id}>
        {row.cells.map((cell, index) => <div role="presentation">
          <span class="table-label" aria-hidden="true">{value({ value: `${columns[index].label}:` })}</span>
          <span role={index === 0 ? 'rowheader' : 'cell'}>{value(cell)}</span>
        </div>)}
      </div>)}
    </div> : <div class="table-stack">
      <dl class="table-record">
        {rows.map(({ id, cells: [label, cell] }) => <div key={id}><dt>{value({ value: `${label.value}:` })}</dt><dd>{value(cell)}</dd></div>)}
      </dl>
    </div>)}
  </div>;
}
