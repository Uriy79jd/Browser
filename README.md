# Glint

A private browser for iPhone and iPad, made of light and glass.

- SwiftUI, WebKit and Metal, built with Xcode 27 for iOS 27 (it runs on iOS 26 too). No dependencies, no account, no server.
- `Glint/Art` holds the shaders. `LightCore.h` works out how eight kinds of glass bend sunlight, one color at a time: a fine net of light is sent through the glass, and where it bunches up on the wall it's bright. Every Liquid Glass button on the home page throws its own small rainbow, and the day's name is cast in glass that really refracts. `VeilCore.h` is the five loading animations and `ShardCore.h` breaks things.
- `Core/Spill.c` sets out the light, `Core/Cast.c` turns letters into solid glass and `Core/Sound.c` synthesizes every sound. Nothing is sampled.
- `Glint/Web` is the browser: tabs, history, downloads, search, and the ad blocker, which turns EasyList, EasyPrivacy and Fanboy's Cookie List into WebKit content rules.
- `Glint/Mind` writes summaries on the phone with Apple Intelligence, or by choosing the most telling sentences where that isn't available.

This is the `light-through-glass` branch. `main` holds Deckle, the same browser made of paper and ink. They have different names and bundle identifiers, so both can be installed at once.

To open it in Xcode: `brew install xcodegen`, `bash Support/lists.sh`, `xcodegen generate`, then open `Glint.xcodeproj`.

Pushing to this branch builds an IPA and puts it under Releases as *Glint, latest build*. Run the workflow by hand with *screenshots* ticked to run the tests and photograph every screen (branch `glint-screenshots`).

The block lists are made by the [EasyList authors](https://easylist.to) and are licensed under GPLv3 or CC BY-SA 3.0. They are fetched when the app is built and aren't part of this repository.
