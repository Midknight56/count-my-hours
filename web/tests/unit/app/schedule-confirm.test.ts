// @vitest-environment happy-dom
import { h, render } from 'preact';
import { act } from 'preact/test-utils';
import { expect, test, vi } from 'vitest';
import workspaceFields from '@shared/fixtures/workspace_fields.sample.json';
import { app, start } from '../../../src/app/core';
import { hoursRepo } from '../../../src/app/hoursView';
import { t } from '../../../src/app/strings';
import { SchedulePhoto } from '../../../src/screens/S06SchedulePhoto';

test('unmarked schedule times stay a proposal until Confirm', async () => {
  history.replaceState(null, '', '/?fake=1&device=available&offline=1');
  await start();
  const root = document.createElement('main');
  document.body.append(root);
  const button = (key: string) => Array.from(root.querySelectorAll('button')).find((item) => item.textContent === t(key));
  const day = '2026-12-14';
  try {
    await app.repo.createWorkspace({ ...workspaceFields, name: 'My job', name_on_schedule: 'Alex' });
    app.demo!.scripts.push({ match: 'Name as written: Alex', steps: [{ text: JSON.stringify({
      days: [{ day, start_written: '9:00', end_written: '5:00', start: '09:00', end: '17:00' }],
    }) }] });
    await act(() => render(h(SchedulePhoto, {}), root));
    await act(() => {
      const input = root.querySelector<HTMLInputElement>('input[type="file"]')!;
      Object.defineProperty(input, 'files', { value: [new File(['picture'], 'schedule.png', { type: 'image/png' })] });
      input.dispatchEvent(new Event('change', { bubbles: true }));
    });
    expect(button('s06.read')?.disabled).toBe(false);
    await act(() => button('s06.read')!.click());
    await vi.waitFor(() => expect(button('s06.confirm')).toBeDefined());
    expect(root.querySelector<HTMLInputElement>('#schedule-0-start')?.value).toBe('09:00');
    expect(root.querySelector<HTMLInputElement>('#schedule-0-end')?.value).toBe('17:00');
    expect((await hoursRepo().read()).records).toHaveLength(0);

    await act(() => button('s06.confirm')!.click());
    await vi.waitFor(async () => {
      const { records } = await hoursRepo().read();
      expect(records.map(({ shift }) => [shift.date, shift.source, shift.planned])).toEqual([[day, 'schedule', true]]);
    });
  } finally {
    await act(() => render(null, root));
    root.remove();
    app.hybrid.queue.stop();
  }
});
