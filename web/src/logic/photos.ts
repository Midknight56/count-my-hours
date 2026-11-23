import type { Attachment } from '@kit';
import { app } from '../app/core';

export function canUsePhoto() {
  return app.state.fake || /\bChrome\//.test(navigator.userAgent) && !/\b(?:Edg|OPR)\//.test(navigator.userAgent);
}

export async function photoPart(file: File): Promise<Attachment | null> {
  if (!['image/jpeg', 'image/png'].includes(file.type) || !file.size) return null;
  const url = await new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result));
    reader.onerror = () => reject(reader.error);
    reader.readAsDataURL(file);
  });
  return { mimeType: file.type, bytes: file.size, base64: url.slice(url.indexOf(',') + 1) };
}
