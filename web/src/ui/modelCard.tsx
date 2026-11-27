// The "model missing" card (3a) and the waiting card for a used up cloud limit.
import { useEffect, useState } from 'preact/hooks';
import type { GateState } from '@kit';
import { t, Button } from './parts';
import { app, useApp, cloudOpen } from '../app/core';
import { modelCheckFailed, type AppGateState } from '../app/modelStatus';
import { time } from '../app/format';
import { useHasCloudUser, waitMessageKey } from './waitMessage';

export function gateReason(kind: string): string {
  if (kind === 'no_api') return t('gate.no_api');
  if (kind === 'unavailable') return t('gate.unavailable');
  if (kind === 'downloadable' || kind === 'downloading') return t('gate.downloadable');
  if (kind === 'error') return t('gate.error');
  return '';
}

/** Check image support separately from text support. This check never starts a download. */
export function usePhotoGate(active: boolean): AppGateState | undefined {
  const { gate } = useApp();
  const [checked, setChecked] = useState<{ base: AppGateState; photo: GateState }>();
  useEffect(() => {
    if (!active || gate.kind === 'checking' || gate.kind === 'no_api' || gate.kind === 'downloading' || gate.kind === 'error') return;
    let current = true;
    void app.hybrid.gate.check(['text', 'image']).then((photo) => {
      if (current) setChecked({ base: gate, photo });
    });
    return () => { current = false; };
  }, [active, gate]);
  if (checked?.base === gate) return checked.photo;
  return gate.kind === 'available' ? undefined : gate;
}

export function ReadModelCard({ gate, onType }: {
  gate: AppGateState | undefined; onType: () => void;
}) {
  if (!gate || gate.kind === 'available') return null;
  const checkFailed = modelCheckFailed(gate);
  const reason = gate.kind === 'downloading'
    ? t('gate.downloading', { pct: Math.round(gate.progress * 100) }) : gateReason(gate.kind);
  return <div class="card" data-state="model-missing">
    <strong>{t(gate.kind === 'checking' ? 'gate.checking' : checkFailed ? 'gate.check_failed' : 'gate.not_ready')}</strong>
    {!checkFailed && reason && <span class="small">{reason}</span>}
    <div class="row-btns">
      <Button onClick={onType}>{t('gate.type_it')}</Button>
      {gate.kind === 'downloadable' && <Button onClick={async () => {
        if (app.hybrid.gate.current().kind === 'downloading') return;
        app.telemetry.log('model_get_start', { platform: 'web' });
        const result = await app.hybrid.gate.get();
        app.telemetry.log('model_get_end', { platform: 'web', ok: result.kind === 'available' ? '1' : '0' });
      }}>{t('gate.get')}</Button>}
    </div>
  </div>;
}

export function ModelMissing({ onType, onCloud }: { onType?: () => void; onCloud?: () => void }) {
  const s = useApp();
  // Downloading shows the bar under the top bar instead (3a); manual work stays available.
  if (s.gate.kind === 'available' || s.gate.kind === 'downloading') return null;
  const cloud = !!onCloud && s.online && cloudOpen();
  const checkFailed = modelCheckFailed(s.gate);
  return (
    <div class="card" data-state="model-missing">
      <strong>{t(s.gate.kind === 'checking' ? 'gate.checking' : checkFailed ? 'gate.check_failed' : 'gate.missing')}</strong>
      {s.gate.kind !== 'checking' && !checkFailed && <span class="small">{gateReason(s.gate.kind)}</span>}
      {(onType || cloud) && <div class="row-btns">
        {onType && <Button onClick={onType}>{t('gate.type_it')}</Button>}
        {cloud && <Button onClick={onCloud}>{t('gate.use_cloud')}</Button>}
      </div>}
    </div>
  );
}

export function WaitCard({ next, saved }: { next?: number; saved?: boolean }) {
  const s = useApp();
  const hasUser = useHasCloudUser(s.account);
  const wait = waitMessageKey(s.online, hasUser);
  if (wait) return <div class="card wait" data-state={s.online ? 'wait-sign-in' : 'no-signal'}>{t(wait)}</div>;
  const at = time(next ?? Date.now() + 3_600_000);
  return <div class="card wait" data-state="wait-cloud">{saved ? t('wait.cloud_saved', { time: at }) : t('wait.cloud', { time: at })}</div>;
}
