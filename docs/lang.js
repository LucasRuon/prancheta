// Language rules for the product site. Pure functions, no DOM access, so they can
// be tested with `node --test Tests/site/`.

/** Key under which the visitor's explicit choice is remembered in localStorage. */
export const STORAGE_KEY = 'prancheta-site-lang';

/**
 * Picks the site language from a browser language list (`navigator.languages`):
 * the first entry that is English or Portuguese wins (any `pt-*` is Portuguese),
 * and English is the fallback when the list has neither.
 *
 * @param {readonly string[] | null | undefined} languages
 * @returns {'pt' | 'en'}
 */
export function resolveLanguage(languages) {
  for (const tag of Array.from(languages ?? [])) {
    const primary = String(tag).trim().toLowerCase().split(/[-_]/)[0];
    if (primary === 'pt') return 'pt';
    if (primary === 'en') return 'en';
  }
  return 'en';
}

/**
 * Validates a remembered choice.
 *
 * @param {unknown} value
 * @returns {'pt' | 'en' | null} null when nothing valid was remembered
 */
export function parseStoredChoice(value) {
  return value === 'pt' || value === 'en' ? value : null;
}

/**
 * Maps the site language code to the value of the `<html lang>` attribute.
 *
 * @param {'pt' | 'en'} language
 * @returns {'pt-BR' | 'en'}
 */
export function htmlLang(language) {
  return language === 'pt' ? 'pt-BR' : 'en';
}
