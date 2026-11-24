// Hash routes. Each screen and sheet has its own route, so the layout gate and tests can open it directly.
import { useEffect, useState } from 'preact/hooks';

export interface Route { name: string; id?: string; q: URLSearchParams }

export function parse(hash: string): Route {
  const [path, query = ''] = hash.replace(/^#\/?/, '').split('?');
  const [name = '', id] = (path ?? '').split('/');
  return { name: name || 'home', id, q: new URLSearchParams(query) };
}

export function go(path: string, replace = false) {
  const h = `#/${path.replace(/^#?\/?/, '')}`;
  if (replace) history.replaceState(null, '', h);
  else location.hash = h;
  if (replace) window.dispatchEvent(new HashChangeEvent('hashchange'));
}

/** Back returns to a named screen, so it always lands on the tab root it came from (3b). */
export const back = (to: string) => go(to);

export function useRoute(): Route {
  const [r, setR] = useState(parse(location.hash));
  useEffect(() => {
    const on = () => { setR(parse(location.hash)); window.scrollTo(0, 0); };
    window.addEventListener('hashchange', on);
    return () => window.removeEventListener('hashchange', on);
  }, []);
  return r;
}

/** The tab root a route belongs to: Week, Stubs, Record or More (the tab key is the route its tab opens). */
const weekRoutes = new Set(['home', 'add-shift', 'shift', 'schedule-photo']);
const stubRoutes = new Set(['pay-stubs', 'stub-check', 'verdict', 'payroll-note']);
export type TabKey = 'home' | 'pay-stubs' | 'record' | 'more';
export function tabOf(name: string): TabKey {
  if (weekRoutes.has(name)) return 'home';
  if (stubRoutes.has(name)) return 'pay-stubs';
  if (name === 'record') return 'record';
  return 'more';
}

export function routeFor(o: { hasWorkspace: boolean; tourDone: boolean; route: string }): string | null {
  if (o.hasWorkspace) return o.route === 'tour' || o.route === 'setup' ? 'home' : null;
  if (['tour', 'setup', 'about'].includes(o.route)) return null;
  return o.tourDone ? 'setup' : 'tour';
}
