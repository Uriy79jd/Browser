#!/usr/bin/env python3
"""Renders the app icons: each bird's wing as four separate layers, so iOS can treat every row of feathers as its own sheet of glass."""
import base64, json, shutil
from pathlib import Path
from playwright.sync_api import sync_playwright

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "Tern/Resources/Icons"
JS = """([bird, row]) => { const c = document.createElement('canvas'); c.width = c.height = 1024; const x = c.getContext('2d');
  const T = {...THEMES[bird], ground: ['#0000', '#0000'], tiers: [THEMES[bird].tiers[row]], depth: 0.001, rim: 0};
  wing(x, 1024, 1024, T); return c.toDataURL('image/png').split(',')[1] }"""

with sync_playwright() as p:
    page = p.chromium.launch().new_page()
    page.add_script_tag(path=str(HERE / "wing.js"))
    grounds = page.evaluate("GROUND")
    shutil.rmtree(OUT, ignore_errors=True)
    for bird, (day, _) in grounds.items():
        icon = OUT / f"{bird.capitalize()}.icon"
        (icon / "Assets").mkdir(parents=True)
        for row in range(4):
            (icon / f"Assets/row{row}.png").write_bytes(base64.b64decode(page.evaluate(JS, [bird, row])))
        hexes = day.split(",")[0].lstrip("#")
        rgb = ",".join(f"{int(hexes[i:i+2], 16) / 255:.5f}" for i in (0, 2, 4))
        (icon / "icon.json").write_text(json.dumps({
            "fill": {"automatic-gradient": f"extended-srgb:{rgb},1.00000"},
            # The first group is the one on top: the shortest feathers.
            "groups": [{"layers": [{"image-name": f"row{r}.png", "name": f"row{r}"}], "shadow": {"kind": "neutral", "opacity": 0.5}, "specular": True,
                        "translucency": {"enabled": False, "value": 0.5}} for r in (3, 2, 1, 0)],
            "supported-platforms": {"circles": ["watchOS"], "squares": "shared"}}, indent=2))
