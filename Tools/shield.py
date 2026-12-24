#!/usr/bin/env python3
"""Turns the public EasyList filters into the files Tern's shield loads.

    git clone --depth 1 https://github.com/easylist/easylist
    python3 Tools/shield.py path/to/easylist

Writes four files to Tern/Resources/Shield:
  core.json     address rules with patterns, plus the exceptions
  servers.txt   one ad or tracker domain per line (Tern expands these itself)
  hide.json     page elements that hold ads
  cookies.json  cookie banners
"""
import json, re, sys
from collections import OrderedDict
from pathlib import Path

SRC = Path(sys.argv[1])
OUT = Path(__file__).resolve().parent.parent / "Tern/Resources/Shield"

NETWORK = [
    "easylist/easylist_adservers.txt", "easylist/easylist_thirdparty.txt", "easylist/easylist_general_block.txt",
    "easylist/easylist_specific_block.txt", "easyprivacy/easyprivacy_general.txt", "easyprivacy/easyprivacy_thirdparty.txt",
    "easyprivacy/easyprivacy_trackingservers.txt", "easyprivacy/easyprivacy_trackingservers_general.txt",
    "easyprivacy/easyprivacy_trackingservers_thirdparty.txt", "easyprivacy/easyprivacy_trackingservers_admiral.txt",
    "easyprivacy/easyprivacy_trackingservers_mining.txt", "easylist_cookie/easylist_cookie_general_block.txt",
    "easylist_cookie/easylist_cookie_thirdparty.txt", "easylist_cookie/easylist_cookie_specific_block.txt",
]
ALLOW = ["easylist/easylist_allowlist.txt", "easyprivacy/easyprivacy_allowlist.txt", "easylist_cookie/easylist_cookie_allowlist.txt"]
TYPES = {"script": "script", "image": "image", "stylesheet": "style-sheet", "xmlhttprequest": "fetch", "media": "media",
         "font": "font", "websocket": "websocket", "ping": "ping", "other": "other", "popup": "popup", "subdocument": "document"}
DOMAIN = re.compile(r"^\|\|([a-z0-9-]+(?:\.[a-z0-9-]+)+)\^$")


def lines(name):
    f = SRC / name
    return [l.strip() for l in f.read_text(errors="ignore").splitlines()] if f.exists() else []


def pattern(p):
    head = tail = ""
    if p.startswith("||"): head, p = r"^[^:]+:(//)?([^/]+\.)?", p[2:]
    elif p.startswith("|"): head, p = "^", p[1:]
    if p.endswith("|"): tail, p = "$", p[:-1]
    p = re.sub(r"\*+", "*", p)
    if not head: p = p.lstrip("*")
    if not tail: p = p.rstrip("*")
    if len(p) < 4: return None
    body = ""
    for c in p:
        if c == "*": body += ".*"
        elif c == "^": body += "[/:?&=]"
        elif c in r".+?$|{}()[]\/": body += "\\" + c if c != "/" else "/"
        else: body += c
    return head + body + tail


def rule(line, action):
    """One filter line to one WebKit rule, or None when WebKit can't express it."""
    text, _, opts = line.partition("$") if not line.startswith("/^") else (None, None, None)
    if not text or not text.isascii() or (text.startswith("/") and text.endswith("/") and len(text) > 1): return None
    trigger, kinds, never = OrderedDict(), [], []
    for o in filter(None, opts.split(",")):
        inv, o = o.startswith("~"), o.lstrip("~")
        if o == "third-party": trigger["load-type"] = ["first-party" if inv else "third-party"]
        elif o in TYPES: (never if inv else kinds).append(TYPES[o])
        elif o == "document" and action == "ignore-previous-rules": return None
        elif o == "document": trigger["load-type"] = ["third-party"]
        elif o.startswith("domain="):
            ds = o[7:].split("|")
            yes, no = ["*" + d for d in ds if d[0] != "~" and d.isascii() and "*" not in d], ["*" + d[1:] for d in ds if d[0] == "~" and d.isascii()]
            if yes: trigger["if-domain"] = yes
            elif no: trigger["unless-domain"] = no
            else: return None
        elif o == "match-case": trigger["url-filter-is-case-sensitive"] = True
        else: return None
    p = pattern(text)
    if not p: return None
    if never and not kinds: kinds = [t for t in TYPES.values() if t not in never and t != "popup"]
    if kinds: trigger["resource-type"] = sorted(set(kinds))
    if kinds == ["document"]: trigger["load-context"] = ["child-frame"]
    return {"trigger": {"url-filter": p, **trigger}, "action": {"type": action}}


def network():
    servers, core = OrderedDict(), []
    for name in NETWORK:
        for l in lines(name):
            if not l or l[0] in "!@[" or "##" in l or "#?#" in l: continue
            bare, _, opts = l.partition("$")
            m = DOMAIN.match(bare)
            if m and opts in ("", "third-party", "document", "document,popup"): servers[m[1]] = 1; continue
            r = rule(l, "block")
            if r: core.append(r)
    # A domain already covered by its parent adds nothing.
    servers = [d for d in servers if not any(".".join(d.split(".")[i:]) in servers for i in range(1, d.count(".")))]
    allow = [r for n in ALLOW for l in lines(n) if l.startswith("@@") for r in [rule(l[2:], "ignore-previous-rules")] if r]
    return servers, core, allow


def hiding(general, specific, exceptions, longest):
    plain = re.compile(r"^[.#][A-Za-z][\w-]*$")
    bad = re.compile(r":-abp|:has-text|:style|:remove|:matches|:xpath|:upward|:contains|\+js|:min-text|:watch")
    ok = lambda s: s.isascii() and not bad.search(s)
    every = [s for n in general for l in lines(n) if l.startswith("##") for s in [l[2:]] if ok(s) and not (plain.match(s) and len(s) > longest)]
    rules = [{"trigger": {"url-filter": ".*", "load-context": ["top-frame"]}, "action": {"type": "css-display-none", "selector": g}} for g in groups(every)]
    skip = sorted({"*" + m[1] for n in exceptions for l in lines(n) for m in [re.match(r"^@@\|\|([a-z0-9.-]+)\^\$(?:generichide|elemhide)", l)] if m})
    if skip: rules.append({"trigger": {"url-filter": ".*", "if-domain": skip}, "action": {"type": "ignore-previous-rules"}})
    sites = OrderedDict()
    for n in specific:
        for l in lines(n):
            d, sep, s = l.partition("##")
            if not sep or not d or d[0] == "!" or "~" in d or "*" in d or not ok(s) or not d.isascii(): continue
            sites.setdefault(d, []).append(s)
    for d, ss in sites.items():
        for g in groups(ss):
            rules.append({"trigger": {"url-filter": ".*", "if-domain": ["*" + x for x in d.split(",")]}, "action": {"type": "css-display-none", "selector": g}})
    return every, rules


VALID = None
def groups(sel, n=60):
    sel = [s for s in OrderedDict.fromkeys(sel) if VALID is None or s in VALID]
    return [", ".join(sel[i:i + n]) for i in range(0, len(sel), n)]


def valid(selectors):
    """One bad selector would switch off its whole group, so ask a real engine first."""
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        b = p.chromium.launch(); page = b.new_page()
        good = page.evaluate("s=>s.filter(x=>{try{document.querySelector(x);return true}catch{return false}})", selectors)
        b.close(); return set(good)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    servers, core, allow = network()
    ads = (["easylist/easylist_general_hide.txt"], ["easylist/easylist_specific_hide.txt"], ["easylist/easylist_allowlist_general_hide.txt", "easylist/easylist_allowlist.txt"], 16)
    cookies = (["easylist_cookie/easylist_cookie_general_hide.txt"], ["easylist_cookie/easylist_cookie_specific_hide.txt"], ["easylist_cookie/easylist_cookie_allowlist.txt"], 21)
    VALID = valid(sorted({l.partition("##")[2] for a in (ads, cookies) for n in a[0] + a[1] for l in lines(n) if "##" in l}))
    (every_a, hide), (every_c, cook) = hiding(*ads), hiding(*cookies)
    dump = lambda name, x: (OUT / name).write_text(json.dumps(x, separators=(",", ":")))
    dump("core.json", core + allow); dump("hide.json", hide); dump("cookies.json", cook); dump("allow.json", allow)
    (OUT / "servers.txt").write_text("\n".join(servers))
    print(f"servers {len(servers)}  core {len(core)}  allow {len(allow)}  hide {len(hide)} rules/{len(every_a)} general  cookies {len(cook)} rules/{len(every_c)} general")
