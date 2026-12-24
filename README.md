# Tern

A small, quick browser for iPhone and iPad, written from scratch in SwiftUI with Liquid Glass. It makes no sounds.

- **Search first.** The keyboard is up when Tern opens. The best match sits closest to your thumb.
- **Brief me.** Reads several pages at once and answers in one, with a link to every source. Apple's on-device model writes it where available; otherwise Tern quotes the pages.
- **Fold.** Pinch in on a page for its summary.
- **One piece of glass.** The bar becomes the search panel, the page menu, or a small pill while you read. Swipe it sideways to change tabs, up to see them all.
- **Eight themes.** Each is a bird's wing, drawn live, by day and by night, with a matching app icon.
- **Light.** Ads, trackers and cookie banners are blocked inside WebKit. Tabs you aren't using go to sleep. At rest it uses no processor time.

## Build

    brew install xcodegen
    xcodegen generate
    open Tern.xcodeproj

Needs iOS 26 or later. Every push to this branch builds `Tern.ipa` (unsigned) and runs the tests.

`Tools/shield.py` rebuilds the block lists from [EasyList](https://easylist.to), and `Tools/icons.py` redraws the icons.
