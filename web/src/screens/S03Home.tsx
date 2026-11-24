import { t } from '../ui/parts';
import { ScreenHead } from '../ui/frame';

export function Home() {
  return (
    <section data-screen="S3" class="stack">
      <ScreenHead title={t('home.title')} />
      <p>{t('home.empty')}</p>
    </section>
  );
}
