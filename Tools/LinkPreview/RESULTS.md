# Link previews in the real panel

The test executable uses the app's same [interactive preview](../../.design/previa-interativa-de-links.md#fatias), with seven in-memory items, a disposable key and its own preferences. It does not start the clipboard monitor. The choice between interactive and static previews lives in the panel and in Privacy.

## How to try it

In Terminal, from the project root, run `zsh Tools/LinkPreview/run.zsh`. In the **Prancheta Preview** window, click **Open Test Shelf**. The shelf closes when it loses focus, but the button lets you reopen it. Close the main window to quit. To reopen without recompiling and see Terminal messages, run `build.noindex/LinkPreview/PranchetaPrevia.app/Contents/MacOS/PranchetaPrevia`.

1. Press **Space** on the article and choose **Enable Interactive Preview**. Scroll below the first screen. Check the image and PDF using the arrow keys.
2. Move quickly across two cards and stop on the third. Check that the page only appears after half a second. Use **Title and Image Only** to revoke access, then enable it again.
3. For each video, check that it starts paused. Click play, pause and resume. Press → during playback and confirm that audio stops and the arrow keys still control the shelf. Repeat by closing with Esc.
4. Check **Open in Browser** when blocked. To test Enter in the main app, use ⇧⌘V with a text editor in the foreground. Direct paste depends on the app's Accessibility permission.

`zsh Tools/LinkPreview/run.zsh --test` tests the logic without visiting sites. `--package` builds and signs the sample app without opening the window.

In Terminal within a graphical session, `zsh Tools/LinkPreview/run.zsh --probe` opens a control HTML document, then checks whether WebKit routes an image and a JavaScript redirect through the filter with simulated DNS. If that step passes, it attempts to load the seven public addresses in separate sessions and reports each document's result. This diagnostic command starts the visits without asking. A `ready` result does not prove playback.

## Manual validation on 2026-12-16

Lucas approved the visuals and confirmed on the Mac that he could open the sites and play the YouTube, Instagram Reels and TikTok examples inside the preview. The macOS version used for this test was not reported. The confirmation applies to the tested examples.

## Automated diagnostics on 2026-12-16

macOS 27.3, Apple Silicon, Xcode 27.3, minimum target macOS 14. The session reported zero displays. The offline HTML control stayed at 0%, and WebKit reported content process termination for every example.

| Example | HTTP request outside the Mac | WebKit without a display | Lucas's manual test |
|---|---|---|---|
| MDN article | 200, HTML | Process terminated | Opening confirmed |
| W3C image | 200, PNG after redirect | Process terminated | Display pending |
| W3C PDF | 200, PDF | Process terminated | Reading pending |
| MDN MP4 | 200, video | Process terminated | Play and pause pending |
| YouTube, Blender | 200, HTML | Process terminated | Playback confirmed |
| Instagram Reels, NASA | 200, HTML | Process terminated | Playback confirmed |
| TikTok, official example | 200, HTML | Process terminated | Playback confirmed |

The addresses used are in [Sample.all](Prototype.swift). The HTTP request confirms the server response, including when that response is a login page.

**Verified locally:** compilation, ad-hoc signing, the `Tests/run.sh` suite, in-memory shelf selection, panel configured without keyboard focus, consent, delay, cancellation and revocation before loading. WebKit compiled content rules for all seven examples. Tests checked nonpersistent session configuration, required media gestures and rejection of unauthorized destinations.

## App integration

**Result on the Mac: all 7 examples worked in Lucas's tests.** In the first round, only the direct MDN MP4 failed. After fix `afa4f5b`, Lucas confirmed `flower.mp4` playback in the panel.

The address responded with `video/mp4` (HTTP 200) and accepted byte ranges (HTTP 206). The corrected version opens `.mp4` links in an HTML player with controls inside the same WebKit session. The automated test checks player selection, address, controls, absence of autoplay and suspension.

The sample filter was replaced by a per-session transport policy. `--test` uses the proxy with controlled resolution and stops each attempt before egress:

| Simulated DNS response | Attempts observed at filter egress |
| --- | --- |
| Private | Zero |
| Public and private for the same name | Zero |
| Public | Only to the approved IP |

Also verified: the real ten-second timeout, the 500 ms delay measured at load start, rejection of downloads and attachments, opening the original address after a simulated redirect, and discarding stale titles and images during A → B → A edits. The shelf received arrow, Esc and Space events with a populated search field. The test observes suspension requests to WebKit without playing audio.

In the environment without a display, integration diagnostics stopped at the local control (0% progress), before visiting the examples. The `URLSession` transport test is independent of these diagnostics.

**Before distribution:** complete the walkthrough on macOS 14 and the current version. Check HTTP redirects and subresources in real WebKit, focus after clicking, pasting, pausing, media interruption and revocation during loading.
