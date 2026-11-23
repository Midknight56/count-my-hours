import { cloudBody } from '@shared/logic/ruleCheck';
import { app, askUp, cloudOpen } from '../app/core';
import { prompts } from '../ai/features';
import { deviceSources, type HoursWorkspace } from '../data/hours';

const feature = 'f4_rules';
export const rulePageInput = (text: string) => ({ prompt: prompts.rules.replace('{text}', () => text) });

export async function queueRules(text: string, source: string) {
  const repo = app.repo;
  const store = app.store;
  const workspace = repo.snap().workspace as HoursWorkspace | null;
  if (!workspace || !source.trim()) return null;
  const body = cloudBody(text, workspace);
  if (!body || (await deviceSources(store, workspace)).some((record) => !cloudBody(text, record))) return null;
  if (store !== app.store) return null;
  const desc = app.hybrid.router.describe(feature, rulePageInput(body.text), { mode: 'ONLY_IN_CLOUD' });
  const approval = await askUp({ ...desc, canRemember: false });
  if (approval !== 'send' || !cloudOpen() || store !== app.store || workspace.id !== app.repo.snap().workspace?.id) return null;
  const job = await app.hybrid.queue.enqueue('f4_rules', feature, { text: body.text, source: source.trim(), workspace: workspace.id },
    { private: true, bytes: desc.bytes, approved: true });
  void app.hybrid.queue.tick();
  return job.id;
}
