import { app } from './core';
import { act } from './act';
import { buildCopy, COPY_MAX_BYTES } from './workspaces';
import { todayIso } from './format';
import { t } from './strings';
export { t };

export async function exportCopy(): Promise<boolean> {
  return (await act('archive', { action: 'save' }, exportCopy0)) === true;
}

async function exportCopy0(): Promise<boolean> {
  app.telemetry.log('save_copy_start');
  const archive = await buildCopy();
  const blob = new Blob([JSON.stringify(archive, null, 2)], { type: 'application/json' });
  if (blob.size > COPY_MAX_BYTES) throw new RangeError(t('err.save'));
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = `count-my-hours-copy-${todayIso()}.json`;
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  app.telemetry.log('save_copy_end', { ok: '1' });
  return true;
}
