import type { Attachment } from '@kit';
import { checkStub, type StubAnswer } from '@shared/logic/stubCheck';
import { app } from '../app/core';
import { prompts } from '../ai/features';
import { emptyStub, stubKeys, type StubInputs } from './stub';

export async function readPaycheck(source: string | Attachment) {
  if (app.state.gate.kind === 'checking') return null;
  const photo = typeof source !== 'string';
  if ((await app.hybrid.gate.check(photo ? ['text', 'image'] : ['text'])).kind !== 'available') return null;
  const result = await app.hybrid.router.runChecked<StubAnswer>('f3_stub', {
    prompt: photo ? prompts.stub : prompts.stub + '\n\n' + source,
    attachments: photo ? [source] : undefined,
  });
  if (!result.ok || !result.value) return null;
  // The route is device-only, even when the backend leaves the source chip unknown.
  const device = !result.sourceReported || result.source === 'device';
  const fields = checkStub(result.value, photo ? undefined : source, device);
  const values = [
    fields.period_start, fields.period_end, fields.regular_minutes, fields.overtime_minutes, fields.rate_cents, fields.gross_cents,
  ] as const;
  const quotes: Partial<StubInputs> = {};
  const inputs = { ...emptyStub };
  for (const [index, key] of stubKeys.entries()) {
    const field = values[index];
    if (!field) continue;
    inputs[key] = String(typeof field.value === 'string' ? field.value : field.value / (index < 4 ? 60 : 100));
    quotes[key] = field.quote;
  }
  return { inputs, quotes, source: result.sourceReported ? result.source : 'unknown' as const };
}
