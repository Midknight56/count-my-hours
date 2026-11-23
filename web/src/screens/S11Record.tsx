import { useState } from 'preact/hooks';
import { formatDay } from '@shared/logic/display';
import { app, guarded } from '../app/core';
import { exportCopy } from '../app/copy';
import { HoursScreen, useHours } from '../app/hoursView';
import { todayIso } from '../app/format';
import { go } from '../app/route';
import { Button, t } from '../ui/parts';
import { exportCsv, exportPdf } from '../logic/export';
import { shiftTimeLabel, stampLabel } from '../logic/hoursDates';

export function RecordScreen() {
  const { data } = useHours();
  const [busy, setBusy] = useState(false);
  const records = data?.records ?? [];

  async function save(format: 'csv' | 'pdf' | 'copy') {
    if (busy) return;
    setBusy(true);
    try {
      const saved = await guarded(async () => {
        if (format === 'copy') return exportCopy();
        const blob = format === 'csv'
          ? new Blob([exportCsv(records)], { type: 'text/csv;charset=utf-8' })
          : new Blob([Uint8Array.from(await exportPdf(records))], { type: 'application/pdf' });
        const link = document.createElement('a');
        const url = URL.createObjectURL(blob);
        link.href = url;
        link.download = 'count-my-hours-' + todayIso() + '.' + format;
        document.body.appendChild(link);
        link.click();
        link.remove();
        setTimeout(() => URL.revokeObjectURL(url), 1000);
        return true;
      });
      app.telemetry.log('hours_record_export', { format, result: saved ? 'success' : 'failed' });
    } finally {
      setBusy(false);
    }
  }

  return <HoursScreen id="S11" title={t('s11.title')} back="home">
    <div class="row-btns">
      <Button disabled={busy || !data} onClick={() => void save('pdf')}>{t('s11.pdf')}</Button>
      <Button disabled={busy || !data} onClick={() => void save('csv')}>{t('s11.csv')}</Button>
      <Button disabled={busy || !data} onClick={() => void save('copy')}>{t('s11.save_copy')}</Button>
    </div>
    {records.length ? records.map(({ shift }) => <div class="card stack-s" key={shift.id}>
      <Button onClick={() => go('shift/' + shift.id)}>
        {shift.struck ? <s>{formatDay(shift.date)}{': '}{shiftTimeLabel(shift.start, shift.end)}</s>
          : <span>{formatDay(shift.date)}{': '}{shiftTimeLabel(shift.start, shift.end)}</span>}
      </Button>
      <span>{t('s11.col_entered')}{': '}{stampLabel(shift.entered_at)}</span>
      {shift.struck && <span>{t('s05.deleted')}</span>}
    </div>) : <p>{t('s11.empty')}</p>}
  </HoursScreen>;
}
