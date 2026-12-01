#!/usr/bin/env python3
"""One-off: add badge_night_sky_subjects (category `badge_night_sky`: ONE painted night sky behind the Badges Night page, four empty
open spots in a rising diagonal where the badge medallions sit as constellation nodes) to prompts.json. No generation, no API calls.
Generating costs about $0.17 (1 image, high quality): `generate_patron_art.py generate -c badge_night_sky` (the user has standing permission).
The spot centres named in the prompt are the SAME fractions Engine/BadgeWallLayout.lua uses (Wall.SCENES.Night.sky.slots), so a
regenerated sky keeps its open spots where the UI expects the badges."""
import json
import pathlib

P = pathlib.Path(__file__).resolve().parent / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))

PROMPT = (
    "a wide painted night sky seen straight on, filling the whole 3:2 frame edge to edge with no black bars, deep midnight blue at the top "
    "fading to a slightly lighter indigo blue near the bottom, calm low contrast, soft small stars scattered in a few sizes, dim and sparse, "
    "a thin pale milky haze drifting across the middle of the sky from lower left to upper right, "
    "a crescent moon in the top right corner (centred about 89 percent across and 11 percent down, about 6 percent of the width), "
    "and along only the very bottom 12 percent of the picture a thin strip of dark tavern roofline silhouette: a few gabled roofs, "
    "chimneys and one tiny warm lit window, nothing taller than that strip. "
    "Exactly FOUR clearly separate, calm, EMPTY round open spots of smooth plain dark blue sky, each about 14 percent of the picture height "
    "across, evenly spaced along a gentle diagonal that rises from the lower left to the upper right, centred at "
    "17 percent across and 64 percent down, 39 percent across and 52 percent down, 61 percent across and 40 percent down, "
    "and 83 percent across and 28 percent down. In each spot and in the clear sky for about 12 percent of the picture height under it "
    "there are no stars, no haze, no clouds and no moon, only smooth dark blue sky, so a round badge and a short line of text can be placed there. "
    "No constellation lines, no figures, no animals, no people, no characters, no text, no letters, no numbers, no logos, no frame or border. "
    "Style: blocky painted Roblox tavern style, chunky shapes, painted texture, matte, calm, low contrast, soft light, "
    "deep blue night palette with a little warm window glow, original art, kid-friendly."
)
d["badge_night_sky_subjects"] = {"badge_night_sky_scene": PROMPT}
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print("badge_night_sky_subjects:", len(d["badge_night_sky_subjects"]))
