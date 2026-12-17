// Language switcher for the product site. The markup holds every text twice
// (data-lang="en" and data-lang="pt-BR"); the stylesheet shows the one that matches
// <html lang>. This module only decides the language and flips that attribute.
import { STORAGE_KEY, resolveLanguage, parseStoredChoice, htmlLang } from './lang.js';

const TITLES = {
  en: 'Prancheta – Clipboard manager for macOS',
  pt: 'Prancheta – Gerenciador de área de transferência para macOS',
};
const DESCRIPTIONS = {
  en: 'Prancheta is a clipboard manager for macOS: history, search inside screenshots, privacy and pinboards. Swift + SwiftUI.',
  pt: 'A Prancheta é um gerenciador de área de transferência para macOS: histórico, busca dentro de prints, privacidade e pinboards. Swift + SwiftUI.',
};

function readChoice() {
  try {
    return parseStoredChoice(localStorage.getItem(STORAGE_KEY));
  } catch {
    return null; // storage blocked: behave as a first visit every time
  }
}

function saveChoice(language) {
  try {
    localStorage.setItem(STORAGE_KEY, language);
  } catch {
    // storage blocked: the choice still applies until the page is closed
  }
}

function apply(language) {
  document.documentElement.lang = htmlLang(language);
  document.title = TITLES[language];
  document.querySelector('meta[name="description"]')?.setAttribute('content', DESCRIPTIONS[language]);
  for (const button of document.querySelectorAll('[data-set-lang]')) {
    button.setAttribute('aria-pressed', String(button.dataset.setLang === language));
  }
}

apply(readChoice() ?? resolveLanguage(navigator.languages));

for (const button of document.querySelectorAll('[data-set-lang]')) {
  button.addEventListener('click', () => {
    const language = parseStoredChoice(button.dataset.setLang);
    if (!language) return;
    saveChoice(language);
    apply(language);
  });
}
