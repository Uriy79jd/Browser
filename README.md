# Wisp

A calm browser for iPhone with a living sky and a droid called Marvin.

- SwiftUI, WebKit and Metal, built with Xcode 27 for iOS 27 (runs on iOS 26 too). No dependencies, no account.
- `Wisp/Art` holds the shaders: `SkyCore.h` (seven skies), `SceneCore.h` (seven more themes), `DroidCore.h` (Marvin), `VeilCore.h` (five loading animations)
- `Wisp/Marvin/Marvin.swift` is how he moves and reacts. He never speaks: thoughts show as small pictures (`ThoughtView`)
- `Wisp/Screens/Deck.swift` moves the stack of tab cards
- `Wisp/Mind/Orders.swift` is what you can tell him to do in plain words
- `Wisp/Web` is the browser: tabs, history, downloads, search, and `Shield.swift`, which turns EasyList and EasyPrivacy into WebKit content rules
- `Wisp/Mind` answers questions about pages and writes Browse for Me pages on the phone with Apple Intelligence, or by finding the right sentences when that isn't available
- `Core/Chime.c` synthesises every sound

To open it in Xcode: `brew install xcodegen`, then `xcodegen generate` and open `Wisp.xcodeproj`.

Pushing to `main` builds an IPA and puts it under Releases. Run the workflow by hand with *screenshots* ticked to also run the tests and photograph each screen (branch `screenshots`).
