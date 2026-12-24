#!/bin/bash
# Fetches the block lists that ship inside the app. Without them the app still works and fetches its own.
mkdir -p Deckle/Lists; cd Deckle/Lists
get() { curl -fsSL --retry 3 -m 90 "$2" -o "$1.tmp" && [ "$(wc -c < "$1.tmp")" -gt 50000 ] && mv "$1.tmp" "$1.txt" || { rm -f "$1.tmp"; echo "could not fetch $1"; }; }
get ads https://easylist.to/easylist/easylist.txt
get trackers https://easylist.to/easylist/easyprivacy.txt
get cookies https://secure.fanboy.co.nz/fanboy-cookiemonster.txt
wc -lc *.txt || true
