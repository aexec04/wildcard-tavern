#!/usr/bin/env python3
"""Generates the 32 Roblox badge icons into claude/launch-art/badges/<id>.png (512x512). Never uploads.
Usage: python3 tools/patron_art/make_badge_icons.py [--only id,id] [--force] [--quality high]"""
import argparse, base64, io, os, pathlib, sys, time
import requests

HERE = pathlib.Path(__file__).resolve().parent
OUT = HERE.parents[1] / "claude" / "launch-art" / "badges"
STYLE = ("Flat hand-painted game badge icon in a blocky Roblox-friendly fantasy style, warm candlelit palette of deep browns, "
         "amber and cream with soft gold rim light, bold simple shapes, one centered emblem inside a round gold ring border on a "
         "dark brown background, square composition, cozy and kid-friendly, no text, no letters, no numbers, no alcohol, "
         "nothing from any other brand or game")
REG = {
    "meadow": "a sunny flower meadow with daisies and a winding path",
    "river": "a stone bridge over a bright river",
    "peaks": "snowy mountain peaks with a banner on top",
    "desert": "sand dunes with a market tent and a palm",
    "swamp": "a marsh with a friendly frog on a lily pad and glowing lanterns",
    "snow": "a frosty pine forest with snowflakes",
    "coast": "a coastal lighthouse over gentle waves",
    "tavern": "a cozy tavern building with a glowing window and a hanging sign without writing",
}
S = {}
for r, d in REG.items():
    S["biome_" + r] = "A silver-and-bronze emblem showing " + d
    S["master_" + r] = "A shining gold crowned emblem showing " + d + ", extra sparkle, laurel leaves"
S.update({
    "wins_1": "A single golden trophy cup with a small ribbon",
    "wins_5": "A golden trophy cup flanked by small stars",
    "wins_25": "A grand golden crown on a velvet cushion with jewels",
    "night_3": "A crescent moon over a tavern roof with stars",
    "night_5": "A crescent moon with many twinkling stars over rooftops",
    "night_8": "A glowing golden key above a candlelit table, bright star",
    "night_10": "A swirling galaxy night sky with a walking lantern path, endless road",
    "minigame_1": "A pair of lucky dice with a sparkle",
    "minigame_10": "A fan of playing cards with a gold crown above",
    "collection_25": "An open storybook with a few glowing pages and a bookmark",
    "collection_50": "A thick open storybook half filled with glowing pages",
    "collection_100": "A tall stack of golden books with a radiant glow",
    "streak_3": "A small warm campfire flame",
    "streak_7": "A bigger bright campfire with sparks",
    "streak_14": "A roaring bonfire with a golden ring of sparks",
    "season_winter_lanterns": "A glowing red paper lantern with snowflakes and holly",
})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only")
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--quality", default="high")
    a = ap.parse_args()
    for line in (HERE / ".env").read_text().splitlines():
        if "=" in line and not line.startswith("#"):
            k, v = line.split("=", 1)
            os.environ.setdefault(k.strip(), v.strip().strip('"').strip("'"))
    key = os.environ.get("OPENAI_API_KEY") or sys.exit("Missing OPENAI_API_KEY")
    from PIL import Image
    OUT.mkdir(parents=True, exist_ok=True)
    ids = a.only.split(",") if a.only else list(S)
    for pid in ids:
        p = OUT / (pid + ".png")
        if p.exists() and not a.force:
            print("skip", pid)
            continue
        for attempt in range(4):
            r = requests.post(
                "https://api.openai.com/v1/images/generations",
                headers={"Authorization": "Bearer " + key},
                json={"model": os.environ.get("IMAGE_MODEL", "gpt-image-1"), "prompt": STYLE + ". Subject: " + S[pid] + ".",
                      "size": "1024x1024", "quality": a.quality, "n": 1},
                timeout=300)
            if r.status_code == 200:
                im = Image.open(io.BytesIO(base64.b64decode(r.json()["data"][0]["b64_json"]))).convert("RGB")
                im.resize((512, 512), Image.LANCZOS).save(p)
                print("made", pid, flush=True)
                break
            low = r.text.lower()
            if r.status_code in (401, 403) or "billing" in low or "quota" in low or "credit" in low:
                sys.exit("STOPPED at %s: HTTP %d %s" % (pid, r.status_code, r.text[:200]))
            if r.status_code in (429, 500, 502, 503):
                time.sleep(5 * (attempt + 1))
                continue
            print("FAILED", pid, r.status_code, r.text[:200])
            break


if __name__ == "__main__":
    main()
