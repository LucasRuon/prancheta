# Contributing to Prancheta

Code, comments, commit messages, pull requests and release notes must be in English.
Every UI string has an English key and a pt-BR translation in Localizable.xcstrings.

The shipped localization identifier is `pt`, containing Brazilian Portuguese text.
This lets all Portuguese preferences, including `pt-PT`, select that translation.
The app's explicit Portuguese language choice writes `pt-BR` to `AppleLanguages`;
macOS resolves it to the shipped `pt.lproj`. English is the development language.

## Adding a UI string

1. Use an English key with SwiftUI's localized text APIs or `String(localized:)`.
   Keep interpolated values and plural variations in the catalog, not in concatenated text.
2. Add the key to `Prancheta/Localizable.xcstrings`, provide the Brazilian Portuguese
   translation under `pt`, and mark it translated. Keep format placeholders compatible.
   Service names and App Shortcuts also have dedicated catalogs in `Prancheta/`.
3. Check both languages. Do not translate stored identifiers, search aliases, sensitive
   data patterns or test input fixtures. Add assertions for new behavior without changing
   existing assertions or the literal proof labels in the approved checks.
4. Run the checks below before submitting a pull request.

## Checks

Run from the repository root on macOS with the Xcode command-line tools installed:

```sh
Tests/run.sh
python3 Tools/check-localizations.py
python3 Tools/check-hardcoded-strings.py
python3 Tools/check-comments.py
python3 Tools/check-comments.py --messages
bash Tests/ToolsTests.sh
bash Tests/old-names.sh
node --test Tests/site/
python3 Tools/check-docs.py
```

`Tests/run.sh` compiles and runs pure Swift logic tests and installer tests.
The Python checks validate catalogs, hardcoded UI strings, comments, messages and
repository documentation. Tool fixtures prove that invalid input is rejected.
The site tests need Node.js and exercise language selection without network access.

For the interface checks, run `zsh Tests/ui-language.sh` in a logged-in graphical
macOS session with access to the login keychain and a working Xcode installation.
It builds a Debug app if needed, renders isolated demo histories in both languages,
and checks the screenshots with OCR and the compiled localization strings.

For the shelf animation, run `zsh Tests/shelf-animation.sh` in the same kind of session.
It opens and closes the real shelf many times (including 20 fresh launches), samples
every frame of each animation and checks the motion, the shadow and the focus.

For release packaging, run `bash Tests/DmgTests.sh` on a Mac with Xcode and Finder
automation access. It builds and inspects both styled and plain disk images,
including the bilingual Read Me and release filename. The release builder is
`scripts/build-dmg.sh`; it removes the previous Release app before building and
rejects unexpected localization folders.

## Releases

`.github/workflows/release.yml` publishes a release when a merge into `main` brings a
version that has no `v<version>` tag yet. On pull requests it runs `Tests/run.sh`, builds
an unsigned `.dmg` and runs `scripts/release-plan.sh`, which fails when the change touches
what ships in the `.dmg` (`Prancheta/`, the Xcode project, `scripts/build-dmg.sh`,
`scripts/dmg/`, `Tools/make-dmg-background.swift`) while the version already has a release.
Raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in that pull request, or add the
`no-release` label when the `.dmg` content does not change.

Describe user-facing changes in a `## Release notes` section of the pull request:
English bullets, then an optional `### Portuguese` subsection with the same bullets.
`scripts/release-notes.py` joins these sections from every pull request merged since the
last tag; pull requests without the section stay out of the notes.

```markdown
## Release notes
- The shelf slides in and out every time.

### Portuguese
- A prateleira desliza ao abrir e fechar, sempre.
```

## Pull requests

Keep each pull request focused on one change. Describe the problem, resulting
behavior, checks actually run and any remaining limitations. Preserve compatibility
with existing history, Keychain identifiers and Shortcuts. Never include real
clipboard history, credentials or generated backups in the repository.
