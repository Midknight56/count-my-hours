import type { GateState } from '@kit';

export function modelCheckFailed(gate: GateState): boolean {
  return gate.kind === 'error' && gate.reason === 'check_failed';
}
