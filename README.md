# Deckle

A private browser for iPhone and iPad, made of paper and ink.

- SwiftUI, WebKit and Metal, built with Xcode 27 for iOS 27 (it runs on iOS 26 too). No dependencies, no account, no server.
- `Deckle/Art` holds the shaders. `InkCore.h` does the marbling and the loading animations: every gesture on the ink can be undone exactly, so each pixel walks backwards through the recipe to find its drop. `PaperCore.h` crumples and shreds.
- `Core/Marble.c` writes the marbled patterns and `Core/Sound.c` synthesises every sound. Nothing is sampled.
- `Deckle/Web` is the browser: tabs, history, downloads, search, and the ad blocker, which turns EasyList, EasyPrivacy and Fanboy's Cookie List into WebKit content rules.
- `Deckle/Mind` writes summaries and one-pagers on the phone with Apple Intelligence, or by choosing the most telling sentences where that isn't available.

To open it in Xcode: `brew install xcodegen`, `bash Support/lists.sh`, `xcodegen generate`, then open `Deckle.xcodeproj`.

Pushing to `main` builds an IPA and puts it under Releases. Run the workflow by hand with *screenshots* ticked to run the tests and photograph every screen (branch `screenshots`).

The block lists are made by the [EasyList authors](https://easylist.to) and are licensed under GPLv3 or CC BY-SA 3.0. They are fetched when the app is built and aren't part of this repository.
