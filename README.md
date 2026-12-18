**English** | [Português](README.pt-BR.md)

<div align="center">

<img src="docs/images/en/icon.png" width="128" alt="Prancheta icon">

# Prancheta

**Everything you copy stays saved, one shortcut away.**

A clipboard manager for macOS, built with Swift and SwiftUI.<br>
Light, fast and private: your history never leaves your Mac.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple)
![Apple Silicon and Intel](https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-ff8a2a)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![Version 1.6.1](https://img.shields.io/badge/version-1.6.1-blue)

**[Website](https://lucasruon.github.io/prancheta/)** · **[Download](https://github.com/LucasRuon/prancheta/releases/latest)**

</div>

<br>

<img src="docs/images/en/shelf.png" alt="The Prancheta shelf open over the screen, with cards of texts, links, images and a hidden password">

## Why Prancheta

macOS only remembers the **last** thing you copied. Prancheta remembers **everything**: yesterday's link, that snippet of code, last week's screenshot, the canned reply you send every day. Press <kbd>⇧</kbd><kbd>⌘</kbd><kbd>V</kbd> in any app, pick the item and it is pasted right where you are.

## Features

### 📋 A history of everything
- **Text, links, images and files**, each on a card with the color and icon of the app it came from
- **Link previews** with title and image on the card. With <kbd>Space</kbd>, you can read pages, view images and PDFs or play compatible videos without leaving the shelf
- **Images from iPhone and iPad** through Universal Clipboard
- **Formatting preserved**: paste with bold, colors and fonts, or without formatting with <kbd>⇧</kbd><kbd>↩</kbd>

### 🔎 Search that finds things
- **Inside images**: the text in screenshots is read on your Mac (OCR) and shows up in search
- **Filters**: `app:slack`, `type:image`, `date:today`, `"exact phrase"`, with suggestions as you type. The Portuguese keys (`tipo:imagem`, `data:hoje`) work too, whatever language the app is in
- **Really fast**: 20 to 40 ms per typed letter, even with 15,000 items in the history

### 🔐 Private by default
- **Local history**: the database stays on your Mac. You control the internet access used by link previews and the update notice
- **Encrypted history**: stored content is encrypted (AES-256) with a key in the macOS Keychain; another program that copies the database cannot read it
- **Sensitive data** (passwords, API keys, cards, CPF and CNPJ, including the alphanumeric format) shows up hidden, can delete itself or never be saved at all
- **Ignores password managers** and any apps you choose
- **Hidden from screen sharing** out of the box (you can show it, if you want)
- **Strips tracking links** (`utm_*`, `fbclid`, `gclid`…) and unwraps Facebook, Instagram and Google links

### 🗂 Organized your way
- **Favorites and pinboards**, colored, with drag and drop
- **Rename and edit** any item
- **Multi-select**: <kbd>⌘</kbd>+click adds or removes a card, <kbd>⇧</kbd>+click or <kbd>⇧</kbd><kbd>←</kbd><kbd>→</kbd> selects a range, <kbd>⌘</kbd><kbd>A</kbd> selects all. Paste, copy, drag, favorite, pin or delete them all at once; texts come out in the order you picked them, one per line
- **Stack**: copy several things and paste them one at a time, in order, with <kbd>⌘</kbd><kbd>V</kbd>
- **Large preview** with <kbd>Space</kbd>
- **Drag into other apps**: links stay links, texts keep their formatting, images and files drop as files (with the name you gave them)

### 🔗 Works with your Mac
- **Shortcuts and Siri**: ready-made actions in the Shortcuts app (and in Spotlight): *Get Recent Prancheta Items*, *Search Prancheta* (with the same `app:`, `type:`, `date:` filters), *Copy Prancheta Item*, *Save Text to Prancheta* and *Open Prancheta History*. Each item returns text, type, source app and date, and images come out as PNG
- **Services menu**: select text in any app and choose **Services → Save to Prancheta** to keep it in the history without touching what is on the clipboard

### 💾 Light on disk
- **Images in HEIC**: about 80% smaller than PNG, with no visible loss
- **Space limit** and retention time are configurable (favorites and pinboards are never deleted)
- **Backup** as a `.zip` to export and import your history

## Shortcuts

| Shortcut | What it does |
|---|---|
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>V</kbd> | Opens and closes the shelf (in any app) |
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>C</kbd> | Opens and closes the Stack |
| <kbd>←</kbd> <kbd>→</kbd> | Picks the item |
| <kbd>↩</kbd> | Pastes into the app you are in |
| <kbd>⇧</kbd><kbd>↩</kbd> | Pastes without formatting |
| <kbd>⌘</kbd><kbd>1</kbd> … <kbd>⌘</kbd><kbd>9</kbd> | Pastes one of the first 9 items directly |
| <kbd>Space</kbd> | Preview |
| <kbd>⌘</kbd><kbd>C</kbd> | Only copies, without pasting |
| <kbd>⇧</kbd><kbd>←</kbd> <kbd>⇧</kbd><kbd>→</kbd> | Stretches the selection across several items |
| <kbd>⌘</kbd><kbd>A</kbd> | Selects all the items on screen |
| <kbd>⌘</kbd><kbd>E</kbd> / <kbd>⌘</kbd><kbd>R</kbd> | Edits / renames |
| <kbd>⌫</kbd> | Deletes the item |
| <kbd>⌘</kbd><kbd>←</kbd> <kbd>⌘</kbd><kbd>→</kbd> | Switches pinboard |
| <kbd>⌘</kbd><kbd>N</kbd> | New text item |
| <kbd>⌘</kbd><kbd>,</kbd> | Settings |

Every shortcut can be changed in **Settings → Shortcuts**.

## Install

### From the Terminal (recommended)

Paste this into Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/LucasRuon/prancheta/main/install.sh | bash
```

On a first install, the [script](install.sh) downloads the latest version, checks the file hash and Prancheta's signature, installs it in **Applications** and opens the app.

To update, run the same command again. If the version in **Applications** is the same or newer, the script says so and exits without downloading the `.dmg` or quitting the app. If there is an update, it downloads and verifies the package, quits Prancheta, replaces the installed copy and opens the app again.

> To force a specific version, even if it is the same as or older than the installed one, use `curl -fsSL https://raw.githubusercontent.com/LucasRuon/prancheta/main/install.sh | PRANCHETA_VERSION=1.6.1 bash`.

### From the `.dmg`

1. Download **`Prancheta-1.6.1.dmg`** from the [Releases](../../releases) page
2. Open the `.dmg` and drag **Prancheta** into the **Applications** folder
3. Open Prancheta. The welcome screen guides the rest

<img src="docs/images/en/welcome-2.png" width="520" alt="Welcome screen: open with the shortcut, allow pasting directly and open at login">

### On first open

**Installed from the `.dmg`? macOS may block the app.** Prancheta is not notarized by Apple yet (that requires the paid developer account), so the first time macOS warns that it cannot verify the app. If you install from the Terminal, you do not see this warning. To allow it:

1. Try to open Prancheta once and dismiss the warning
2. Go to **System Settings → Privacy & Security**
3. Scroll to the notice about Prancheta and click **Open Anyway**

> Prefer the Terminal? `xattr -dr com.apple.quarantine /Applications/Prancheta.app` does the same.

The same steps are on the site: <https://lucasruon.github.io/prancheta/>.

**Accessibility permission.** To paste directly into the app you are in, Prancheta simulates <kbd>⌘</kbd><kbd>V</kbd>, and macOS asks for permission to do that. Without it, the app works normally but only copies the item (you paste with <kbd>⌘</kbd><kbd>V</kbd>).

> **The permission is already on and the app asks again?** macOS ties the permission to the app file. In builds signed without a certificate (ad-hoc), every new version is "another app": the switch in System Settings stays on, but it applies to the old version. Prancheta recognizes this, explains it and, under **Fix and Allow**, deletes the old entry and asks for the permission again. Future releases are always signed with the same certificate, so the permission is kept across versions (the first update to that signature still asks once).

> **Choose "Replace".** If macOS asks what to do because there is already a Prancheta in Applications, choose **Replace** (with Prancheta quit). **Keep Both** leaves two copies, and they fight over the clipboard and the shortcut. If that happens, Prancheta warns you on launch and shows where the other copy is. It also warns you if it is opened from inside the `.dmg`, without being dragged to Applications.

### Updating

When a new version is out, Prancheta tells you in the menu bar menu (**Download Version X…**). You can also check in **Settings → General → Check Now**. To update, quit Prancheta (menu bar icon → **Quit Prancheta**), open the new `.dmg` and drag it to Applications, choosing **Replace**. Your history and settings stay.

> **On the first update to the version with a fixed signature, macOS asks for Keychain access one last time.** The history is encrypted with a key stored in the Keychain, and macOS confirms when an app it does not know yet wants to read it. Type your Mac password and choose **Always Allow**. From then on, new versions are always signed with the same certificate, macOS recognizes them as the same app and stops asking (the same goes for the Accessibility permission).

## Privacy

<img src="docs/images/en/privacy.png" width="420" align="right" alt="Privacy settings">

- The history lives in `~/Library/Application Support/Prancheta`. The content of each item (text, name, image, formatting, link preview and OCR text) is **encrypted with AES-256**, using a key kept in the macOS Keychain (item "Prancheta: chave do histórico"). Only the data needed to sort and filter stays open: date, type, source app, favorite and pinboard names
- **Do not delete the key from the Keychain**: without it, the history cannot be read. If it goes missing, Prancheta warns you and offers to start a new history (the old one goes to the Trash)
- The first launch after updating to the version with encryption encrypts the history that already existed (a few seconds with 16,000 items) and compacts the database, so no old text is left in the file. Copies made before that (Time Machine, for example) stay in plain text
- The exported backup (Settings → General → Backup → Export History…) is **not** encrypted: keep it somewhere safe
- **Do not go back to a version from before encryption**: it opens the database, but shows and pastes the encrypted content (`enc1:…`) instead of the text. Nothing is lost, and going back to the new version fixes it
- **Generate Link Previews** fetches the title and image when you copy or show a card. Turning this option off in Settings → Privacy also turns off the interactive preview
- **Interactive link preview** is a separate choice. On the first eligible preview, choose **Turn On Interactive Preview** or **Title and Image Only**. You can change the choice in Privacy. When enabled, the page and third-party resources may receive a visit when the preview opens or when you pause on another link for half a second. The session is temporary and does not use your browser login
- The interactive preview uses HTTPS on the default port. Links identified as sensitive, local or single-use are left out. If a site requires a login or blocks display, use **Open in Browser** to reach the original address. When you switch items or close the preview, playback stops
- The **new version notice** checks GitHub once a day and can be turned off in Settings → General
- OCR on images uses Apple's Vision, **on your Mac**
- To erase everything: quit the app and delete the folder above

<br clear="right">

## FAQ

### Is there a version for Windows or Linux?

No. Prancheta is for macOS 14 or later only; there is no Windows or Linux version. It relies on macOS features (AppKit, Accessibility, Vision and the Keychain), so a version for another system would be a different product.

### Does my clipboard history leave my Mac?

No. The history stays in a local database, encrypted with a key in your Keychain. Prancheta only goes online for link previews and the daily update check, and you can turn both off in Settings.

### Can I use Prancheta in English and Portuguese?

Yes. The filters in the search box accept English and Portuguese keys (`type:image` and `tipo:imagem` do the same thing), whatever language the app is in.

## For developers

Read [CONTRIBUTING.md](CONTRIBUTING.md) for language rules and development checks.

**Requirements:** Xcode 26 or later (Swift 6.2), macOS 14+.

```bash
git clone https://github.com/LucasRuon/prancheta.git
cd prancheta
open Prancheta.xcodeproj        # then ⌘R in Xcode
```

| Command | What it does |
|---|---|
| `./Tests/run.sh` | Runs the logic tests (sensitive data detector, link cleaning, search filters, encryption, link safety and backups) |
| `zsh Tools/LinkPreview/run.zsh --test` | Tests the interactive preview with in-memory data. Without `--test`, it opens the sample shelf for [verification on a Mac](Tools/LinkPreview/RESULTS.md) |
| `./scripts/build-dmg.sh` | Builds in Release and produces `dist/Prancheta-<version>.dmg` |
| `./scripts/create-certificate.sh` | Creates, once, the self-signed "Prancheta Code Signing" certificate that `build-dmg.sh` uses to always sign with the same identity (keeps the Accessibility permission across versions) |
| `swift Tools/make-icon.swift <folder>` | Redraws the app icon |
| `swift Tools/make-dmg-background.swift <folder>` | Redraws the `.dmg` window background (`build-dmg.sh` already does this) |
| `python3 Tools/generate-test-history.py <out.zip> [count]` | Generates a fake backup with many items, to test performance |
| `python3 Tools/demo-history.py <out.zip> <image.heic> <link-preview.heic>` | Generates a demo backup with neutral examples, for the README images |
| `python3 Tools/paste-to-prancheta.py <out.zip>` | Converts the Paste (Setapp) history into a Prancheta backup |

**Keep a copy of the certificate.** The private key of "Prancheta Code Signing" (created by `scripts/create-certificate.sh`) exists only in this Mac's keychain, and it is what makes each new version recognized as the same app. To keep it: open **Keychain Access**, go to **login → My Certificates**, right-click **Prancheta Code Signing → Export…**, choose the `.p12` format, set a password and store the file off this Mac (in a password manager, for example). To sign on another Mac, open the `.p12` there and import it into the login keychain. Never put this file in the repository. If the key is lost, a new certificate becomes "another app" to macOS: people who update redo the Accessibility permission and the Keychain access once.

**Releases are published on merge.** `.github/workflows/release.yml` runs the tests and builds the `.dmg` on every pull request, and fails when a pull request changes what goes into the `.dmg` while keeping a version that already has a release (raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`, or add the `no-release` label when the `.dmg` content does not change). When a merge into `main` brings a version without a release, the workflow builds the `.dmg` signed with "Prancheta Code Signing" and publishes the release, with notes taken from the `## Release notes` section of each merged pull request (see [CONTRIBUTING.md](CONTRIBUTING.md#releases)). The certificate reaches the workflow through the repository secrets `PRANCHETA_SIGNING_P12` (the exported `.p12` in base64) and `PRANCHETA_SIGNING_P12_PASSWORD`.

The app also has a few command-line modes, useful for maintenance:

```bash
Prancheta --importar backup.zip                      # imports a backup
```

The modes that **read** the history only exist in development builds (Debug, or Release with `DEV_TOOLS`). In the published app, any program could run them and walk away with the decrypted history. Always use them with a test database in `PRANCHETA_STORE_DIR` (it gets its own key in the Keychain):

```bash
xcodebuild -project Prancheta.xcodeproj -scheme Prancheta -configuration Release \
    -derivedDataPath build.noindex/devtools CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS=\$(inherited) DEV_TOOLS" build
P=build.noindex/devtools/Build/Products/Release/Prancheta.app/Contents/MacOS/Prancheta
PRANCHETA_STORE_DIR=<folder> $P --exportar backup.zip [--com-sensiveis]   # exports the history
PRANCHETA_STORE_DIR=<folder> $P --medir-desempenho                        # measures search and shelf drawing
PRANCHETA_STORE_DIR=<folder> $P --cifrar-historico                        # encrypts an old database and exits
PRANCHETA_STORE_DIR=<folder> $P --capturar-telas <output>                 # README images
```

<details>
<summary><b>How the code is organized</b></summary>

```
Prancheta/
├── App/        app start, menu bar and command line
├── Models/     database (SwiftData): items, pinboards and migration
├── Services/   capture, paste, shortcuts, OCR, link preview, backup,
│               sensitive data detector, link cleaning, search
├── Shelf/      the shelf: cards, preview and editing
├── Stack/      the Stack
├── Intents/    Shortcuts app and Siri actions
├── Settings/   settings window
└── Welcome/    welcome screen
Tests/          pure logic tests
Tools/          icon, test and demo history
scripts/        .dmg generation
```

</details>

<details>
<summary><b>Under the hood, for those learning</b></summary>

- macOS does not tell you when something is copied: every half second the app looks at the clipboard's `changeCount`
- The shelf is an `NSPanel` that receives the keyboard **without activating the app**; that is why the app you were in stays in front and the simulated <kbd>⌘</kbd><kbd>V</kbd> lands in the right place
- The global shortcut uses the Carbon API `RegisterEventHotKey`, which does not ask for permission
- Search uses an index already stripped of accents and looks with `memmem`: with 15,000 items, each letter takes 20 to 40 ms (it used to be up to 600 ms)

</details>

---

<div align="center">
<sub>Made with Swift, SwiftUI and SwiftData by <a href="https://github.com/LucasRuon">Lucas Ruon</a>.</sub>
</div>
