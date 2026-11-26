// @vitest-environment happy-dom
import { h, render } from 'preact';
import { act } from 'preact/test-utils';
import { expect, it, vi } from 'vitest';
import { app, start } from '../../../src/app/core';
import { PayrollNote } from '../../../src/screens/S10PayrollNote';

it('shows a device timeout and lets the user edit the payroll note by hand', async () => {
  history.replaceState(null, '', '/?fake=1&device=available&offline=1&seed=punch');
  const root = document.createElement('main');
  await start();
  const generate = vi.fn(() => new Promise<never>(() => {}));
  const model = vi.spyOn(app.demo!, 'model').mockReturnValue({ generate, stream: generate });
  const button = (words: string) => [...root.querySelectorAll('button')].find((item) => item.textContent === words)!;
  try {
    await act(() => render(h(PayrollNote, { id: 'stub-nov2' }), root));
    await vi.waitFor(() => expect(button('Write')).toBeDefined());
    vi.useFakeTimers();
    await act(() => button('Write').click());
    await act(async () => { await vi.advanceTimersByTimeAsync(90_000); });
    expect(generate).toHaveBeenCalledOnce();
    expect(root.querySelector('[role=status]')?.textContent).toBe('This device could not read it. Try again or type it.');
    await act(() => button('Edit').click());
    expect(root.querySelector<HTMLInputElement>('#payroll-subject')?.readOnly).toBe(false);
    const body = root.querySelector<HTMLTextAreaElement>('#payroll-body')!;
    expect(body.readOnly).toBe(false);
    await act(() => {
      body.value = 'Please check my hours.';
      body.dispatchEvent(new Event('input', { bubbles: true }));
    });
    expect(body.value).toBe('Please check my hours.');
    expect(button('Copy').disabled).toBe(false);
  } finally {
    await act(() => render(null, root));
    app.hybrid.queue.stop();
    model.mockRestore();
    vi.useRealTimers();
  }
});
