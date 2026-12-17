// Language resolution for the product site: first English or Portuguese entry of
// navigator.languages wins, English otherwise. Run: node --test Tests/site/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { resolveLanguage } from '../../docs/lang.js';

test('pt-BR,en resolves to pt', () => {
  assert.equal(resolveLanguage(['pt-BR', 'en']), 'pt');
});

test('de,pt-PT resolves to pt', () => {
  assert.equal(resolveLanguage(['de', 'pt-PT']), 'pt');
});

test('es resolves to en', () => {
  assert.equal(resolveLanguage(['es']), 'en');
});

test('en-US,pt-BR resolves to en', () => {
  assert.equal(resolveLanguage(['en-US', 'pt-BR']), 'en');
});

test('empty list resolves to en', () => {
  assert.equal(resolveLanguage([]), 'en');
});
