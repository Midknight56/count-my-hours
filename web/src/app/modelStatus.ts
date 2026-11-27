import type { GateState } from '@kit';

export type AppGateState = GateState | { kind: 'checking' };

export function modelCheckFailed(gate: AppGateState): boolean {
  return gate.kind === 'error' && gate.reason === 'check_failed';
}
