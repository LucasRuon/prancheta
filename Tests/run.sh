#!/bin/zsh
# Compila os arquivos de lógica pura do app junto com os testes e roda.
set -e
cd "$(dirname "$0")/.."
OUT=$(mktemp -d)
APP_FILES=(
  MeuPaste/Services/SensitiveDetector.swift
  MeuPaste/Services/LinkCleaner.swift
  MeuPaste/Services/SearchQuery.swift
)
xcrun swiftc -O $APP_FILES Tests/TestSupport.swift Tests/*Tests.swift Tests/main.swift -o "$OUT/testes"
"$OUT/testes"
