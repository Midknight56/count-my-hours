import strings from '../tables/strings.domain.en.json';

export const slots = ['NAME', 'EMPLOYER', 'PERIOD', 'HOURS_LOGGED', 'HOURS_PAID', 'GAP_HOURS', 'GAP_MONEY'] as const;
export type SlotValues = Partial<Record<typeof slots[number], string>>;
export interface Note { subject: string; body: string }
export type GapKind = 'short' | 'over';

const token = /\{\{([A-Z_]+)\}\}/g;

export function checkNote(note: Note): boolean {
  const both = note.subject + '\n' + note.body;
  const text = both.replace(token, '');
  return Boolean(note.subject.trim() && note.body.trim())
    && !/\p{N}|[{}]|\b(?:wage\s+theft|illegal(?:ly)?|broke\s+the\s+law)\b/iu.test(text)
    && both.trim().split(/\s+/).length < 120
    && slots.every((slot) => both.includes(`{{${slot}}}`))
    && [...both.matchAll(token)].every((match) => slots.some((slot) => slot === match[1]));
}

/** Fill once, and refuse to export if a slot is empty or any braces remain. */
export function fillNote(template: Note, values: SlotValues): Note | null {
  if (!checkNote(template)) return null;
  const fill = (text: string) => text.replace(token, (mark, slot: string) => {
    const value = values[slot as keyof SlotValues];
    return value?.trim() ? value : mark;
  });
  const note = { subject: fill(template.subject), body: fill(template.body) };
  return /[{}]/.test(note.subject + note.body) ? null : note;
}

export function builtinNote(): Note {
  return { subject: strings['s10.builtin_subject'], body: strings['s10.builtin_body'] };
}

export function cloudBody(kind: GapKind, tone: 'polite'): { kind: GapKind; tone: 'polite' } | null {
  return (kind === 'short' || kind === 'over') && tone === 'polite' ? { kind, tone } : null;
}
