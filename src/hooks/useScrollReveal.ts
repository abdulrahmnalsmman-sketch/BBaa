import { useEffect } from 'react';

/**
 * Adds `.reveal-in` to every `[data-reveal]` element the first time it scrolls
 * into view. Re-run by changing `deps`. Additive only — touches no existing UI.
 */
export function useScrollReveal(deps: unknown[] = []) {
  useEffect(() => {
    const elements = Array.from(document.querySelectorAll<HTMLElement>('[data-reveal]:not(.reveal-in)'));
    if (elements.length === 0) return;
    const observer = new IntersectionObserver((observed) => {
      observed.forEach((entry) => {
        if (!entry.isIntersecting) return;
        const el = entry.target as HTMLElement;
        const delay = Number(el.dataset.reveal || 0);
        window.setTimeout(() => el.classList.add('reveal-in'), delay);
        observer.unobserve(el);
      });
    }, { threshold: 0.08 });
    elements.forEach((el) => observer.observe(el));
    return () => observer.disconnect();
  }, deps);
}
