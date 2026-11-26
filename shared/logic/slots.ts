import strings from '../tables/strings.domain.en.json';

export const slots = ['NAME', 'EMPLOYER', 'PERIOD', 'HOURS_LOGGED', 'HOURS_PAID', 'GAP_HOURS', 'GAP_MONEY'] as const;
export type SlotValues = Partial<Record<typeof slots[number], string>>;
export interface Note { subject: string; body: string }
export type GapKind = 'short' | 'over';

const token = /\{\{([A-Z_]+)\}\}/g;
// h, hr, hrs, hour or hours, in any letter case.
const unit = '[Hh](?:[Oo][Uu][Rr][Ss]?|[Rr][Ss]?)?';
// An hours slot with the unit words beside it, or else any slot.
const filledSlot = new RegExp(
  `(?:\\b(?:${unit})\\b[ \\t]+)?\\{\\{(HOURS_LOGGED|HOURS_PAID|GAP_HOURS)\\}\\}((?:[ \\t]*-?[ \\t]*\\b(?:${unit})\\b)*)|\\{\\{([A-Z_]+)\\}\\}`, 'g');
const wordsAfter = new RegExp(`[ \\t]*-?[ \\t]*(?:${unit})`, 'g');
const ownUnit = new RegExp(`\\s*(?:${unit})$`);

/** With no employer saved, the note names none: "at X" goes, and a greeting stays a greeting. */
function dropEmployer(text: string): string {
  return text
    .replace(/\{\{EMPLOYER\}\}['’]s/g, 'the')
    .replace(/[ \t]+(?:at|with|from|for|of)[ \t]+\{\{EMPLOYER\}\}/gi, '')
    .replace(/\bDear[ \t]+\{\{EMPLOYER\}\}(?=\s*(?:[,:!]|$))/g, 'Hello')
    .replace(/^\{\{EMPLOYER\}\}[ \t]*/gm, '')
    .replace(/[ \t]*\{\{EMPLOYER\}\}/g, '');
}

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
  const fill = (text: string) => (values.EMPLOYER?.trim() ? text : dropEmployer(text)).replace(filledSlot,
    (found: string, hoursSlot: string | undefined, after: string | undefined, other: string | undefined) => {
      const value = values[(hoursSlot ?? other) as keyof SlotValues];
      if (!value?.trim()) return found;
      if (!hoursSlot || found === `{{${hoursSlot}}}`) return value;
      // A unit word stands beside the number, so the number drops its own and the unit is said once.
      const number = value.replace(ownUnit, '');
      const said = after?.match(wordsAfter);
      if (!said) return found.slice(0, found.indexOf('{{')) + number;
      return number + said.reduce((best, next) => (next.replace(/[ \t-]/g, '').length > best.replace(/[ \t-]/g, '').length ? next : best));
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
