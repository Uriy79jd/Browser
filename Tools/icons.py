#!/usr/bin/env python3
"""Renders the app icons from the same drawing the app uses.

The main icon is an Icon Composer document: each row of feathers is its own layer, so iOS can light it as glass.
The seven alternates are flat pictures at the exact sizes phones and iPads ask for, which keeps the app small.
"""
import base64, json, shutil
from pathlib import Path
from playwright.sync_api import sync_playwright

HERE = Path(__file__).resolve().parent
RES = HERE.parent / "Tern/Resources"
DRAW = """([bird, rows, side, clear]) => { const c = document.createElement('canvas'); c.width = c.height = side; const x = c.getContext('2d', {alpha: clear});
  const T = {...THEMES[bird], ground: clear ? ['#0000', '#0000'] : GROUND[bird][0].split(','), tiers: rows.map(r => THEMES[bird].tiers[r]), ...(clear ? {depth: 0.001, rim: 0} : {})};
  wing(x, side, side, T); return c.toDataURL('image/png').split(',')[1] }"""
SIZES = [("iphone", "60x60", 2), ("iphone", "60x60", 3), ("ipad", "76x76", 2), ("ipad", "83.5x83.5", 2), ("iphone", "40x40", 2), ("iphone", "40x40", 3), ("iphone", "29x29", 2), ("iphone", "29x29", 3)]

with sync_playwright() as p:
    page = p.chromium.launch().new_page()
    page.add_script_tag(path=str(HERE / "wing.js"))
    draw = lambda *a: base64.b64decode(page.evaluate(DRAW, list(a)))
    icon = RES / "Icons/Tern.icon"
    shutil.rmtree(RES / "Icons", ignore_errors=True)
    (icon / "Assets").mkdir(parents=True)
    for r in range(4): (icon / f"Assets/row{r}.png").write_bytes(draw("tern", [r], 1024, True))
    (icon / "icon.json").write_text(json.dumps({
        "fill": {"automatic-gradient": "extended-srgb:0.93333,0.94510,0.95686,1.00000"},
        # The first group is the one on top: the shortest feathers.
        "groups": [{"layers": [{"image-name": f"row{r}.png", "name": f"row{r}"}], "shadow": {"kind": "neutral", "opacity": 0.5}, "specular": True,
                    "translucency": {"enabled": False, "value": 0.5}} for r in (3, 2, 1, 0)],
        "supported-platforms": {"circles": ["watchOS"], "squares": "shared"}}, indent=2))
    cat = RES / "Icons.xcassets"
    shutil.rmtree(cat, ignore_errors=True); cat.mkdir()
    (cat / "Contents.json").write_text('{"info":{"author":"xcode","version":1}}')
    for bird in page.evaluate("Object.keys(THEMES)")[1:]:
        d = cat / f"{bird.capitalize()}.appiconset"; d.mkdir(); images = []
        for idiom, size, scale in SIZES:
            side = round(float(size.split("x")[0]) * scale); name = f"{side}.png"
            (d / name).write_bytes(draw(bird, [0, 1, 2, 3], side, False))
            images.append({"idiom": idiom, "size": size, "scale": f"{scale}x", "filename": name})
        (d / "Contents.json").write_text(json.dumps({"images": images, "info": {"author": "xcode", "version": 1}}))
