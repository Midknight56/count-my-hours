import enums from '../schemas/domain_enums.json';

export interface DeviceOnlyText {
  own_name?: string;
  employer_name?: string;
  name_on_schedule?: string;
  stub_picture?: unknown;
  stub_text?: string;
  schedule_picture?: unknown;
  schedule_text?: string;
}

type Topic = 'overtime' | 'breaks' | 'minimum_wage' | 'pay_stub' | 'call_in' | 'other';
export interface RuleAnswer { cards: Array<{ topic: Topic; quote: string }> }

const normalize = (text: string) => text.normalize('NFKC').trim().replace(/\s+/g, ' ').toLowerCase();

function names(fields: DeviceOnlyText): string[] {
  return [fields.own_name, fields.employer_name, fields.name_on_schedule].filter((name): name is string => Boolean(name?.trim()));
}

export function removeNames(line: string, fields: DeviceOnlyText): string {
  let clean = line.normalize('NFKC');
  const values = names(fields).sort((a, b) => b.length - a.length);
  for (const value of values) {
    const pattern = value.normalize('NFKC').trim().split(/\s+/)
      .map((part) => part.replace(/[^\p{L}\p{N}\s]/gu, '\\$&')).join('\\s+');
    clean = clean.replace(new RegExp(pattern, 'gi'), '');
  }
  return clean;
}

export function containsDeviceOnly(text: string, fields: DeviceOnlyText): boolean {
  const clean = normalize(text);
  const values = [...names(fields), fields.stub_text, fields.schedule_text, fields.stub_picture, fields.schedule_picture];
  return values.some((value) => {
    const privateText = typeof value === 'string' && normalize(value);
    return Boolean(privateText && clean.includes(privateText));
  });
}

export function cloudBody(publicPageText: string, deviceOnly: DeviceOnlyText): { text: string } | null {
  if (!publicPageText.trim() || containsDeviceOnly(publicPageText, deviceOnly)) return null;
  return { text: publicPageText };
}

export function checkRules(text: string, answer: RuleAnswer) {
  return answer.cards.filter(({ topic, quote }) => enums.$defs.topic.enum.includes(topic) && quote.trim() && text.includes(quote))
    .map(({ topic, quote }) => ({ topic, quote }));
}
