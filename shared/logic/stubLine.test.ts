import { describe, expect, it } from 'vitest';
import { checkStub, type StubAnswer } from './stubCheck';
import shared from '../fixtures/logic/stub_line_cases.json';

describe('a pasted stub whose quote is only the label', () => {
  it.each(shared.cases)('$name', ({ source, answer, expected }) => {
    expect(checkStub(answer as StubAnswer, source)).toEqual(expected);
  });

  it('changes nothing for a photo: there is no text to look along', () => {
    const { answer } = shared.cases[0]!;
    expect(Object.values(checkStub(answer as StubAnswer)).filter(Boolean)).toEqual([]);
  });
});
