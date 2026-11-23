import { buildCsv, type ShiftRecord } from '@shared/logic/record';
import { t } from '../app/strings';

export const exportCsv = buildCsv;

export async function exportPdf(records: readonly ShiftRecord[]): Promise<Uint8Array> {
  const { PDFDocument, StandardFonts } = await import('pdf-lib');
  const doc = await PDFDocument.create();
  const font = await doc.embedFont(StandardFonts.Helvetica);
  const bold = await doc.embedFont(StandardFonts.HelveticaBold);
  const supported = new Set(font.getCharacterSet());
  const margin = 46;
  const size = 11;
  const pageSize: [number, number] = [612, 792];
  let page = doc.addPage(pageSize);
  let y = page.getHeight() - margin;

  function print(text: string, heading = false) {
    const face = heading ? bold : font;
    const fontSize = heading ? 16 : size;
    const maxWidth = pageSize[0] - 2 * margin;
    const safe = [...text].map((char) => supported.has(char.codePointAt(0)!) || char === '\n' ? char : ' ').join('');
    for (const paragraph of safe.split(/\r?\n/)) {
      let line = '';
      for (const word of paragraph.split(/\s+/)) {
        if (line && face.widthOfTextAtSize(line + ' ' + word, fontSize) > maxWidth) {
          draw(line);
          line = '';
        }
        let rest = word;
        while (face.widthOfTextAtSize(rest, fontSize) > maxWidth) {
          let length = 1;
          while (face.widthOfTextAtSize(rest.slice(0, length + 1), fontSize) <= maxWidth) length++;
          draw(rest.slice(0, length));
          rest = rest.slice(length);
        }
        line = line ? line + ' ' + rest : rest;
      }
      draw(line);
    }

    function draw(line: string) {
      if (y < margin) {
        page = doc.addPage(pageSize);
        y = page.getHeight() - margin;
      }
      if (line) page.drawText(line, { x: margin, y, size: fontSize, font: face });
      y -= fontSize + 5;
    }
  }

  const value = (field: string | number | boolean) => typeof field === 'boolean' ? t(field ? 's11.yes' : 's11.no') : field;
  const fieldKeys = { date: 'date', start: 'start', end: 'end', unpaid_break_min: 'break', note: 'note', planned: 'planned', struck: 'struck' };
  print(t('s11.title'), true);
  if (!records.length) print(t('s11.empty'));
  for (const { shift, revisions } of records) {
    y -= 12;
    print(shift.date + '  ' + shift.id, true);
    print(t('s11.col_start') + '  ' + shift.start);
    print(t('s11.col_end') + '  ' + shift.end);
    print(t('s11.col_entered') + '  ' + shift.entered_at);
    print(t('s11.col_break') + '  ' + shift.unpaid_break_min);
    print(t('s11.col_source') + '  ' + t(`s11.source_${shift.source}`));
    print(t('s11.col_planned') + '  ' + value(shift.planned));
    print(t('s11.col_struck') + '  ' + value(shift.struck));
    if (shift.note) print(t('s11.col_note') + '  ' + shift.note);
    for (const row of revisions) {
      print(row.at + '  ' + t(`s11.col_${fieldKeys[row.field]}`) + '  ' +
        value(row.old) + '  ' + t('range', { start: '', end: '' }).trim() + '  ' + value(row.new));
    }
  }
  return doc.save();
}
