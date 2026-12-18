#!/bin/zsh
# Compile the app's pure logic files with the tests and run them.
set -e
cd "$(dirname "$0")/.."
/bin/bash Tests/InstallerTests.sh
/bin/bash Tests/ReleaseTests.sh
OUT=$(mktemp -d)
APP_FILES=(
  Prancheta/Services/SensitiveDetector.swift
  Prancheta/Services/LinkCleaner.swift
  Prancheta/Services/SearchQuery.swift
  Prancheta/Services/LinkSafety.swift
  Prancheta/Services/BackupSafety.swift
  Prancheta/Services/Sealer.swift
  Prancheta/Services/AppVersion.swift
  Prancheta/Services/InstallCheck.swift
  Prancheta/Services/AccessibilityState.swift
  Prancheta/Services/AppLanguage.swift
  Prancheta/Services/ShelfMotion.swift
  Prancheta/Services/PasteKey.swift
  Prancheta/Services/PasteboardMarkers.swift
  Prancheta/Services/FocusHandoff.swift
)
xcrun swiftc -O $APP_FILES Tests/TestSupport.swift Tests/*Tests.swift Tests/main.swift -o "$OUT/testes"
"$OUT/testes"
