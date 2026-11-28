#!/usr/bin/env python3
"""One-off: add the shop_card_mat prompt (felt placemat with a wooden tray lip under each Counter offer). No API calls."""
import json, pathlib
P = pathlib.Path(__file__).resolve().parent / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))
STYLE = (", flat hand painted Roblox tavern style, chunky shapes, soft painted shading, matte, calm, soft warm light, "
         "warm dark wood and deep green felt palette, original art, no text, no letters, no numbers, no logos, kid-friendly")
MAG = ", flat solid pure magenta #FF00FF background with no gradient and no shadow on it, clean sharp edges"
d["shop_scene_subjects"]["shop_card_mat"] = (
    "a single empty rectangular felt placemat for one playing card to rest on, seen straight from the front and slightly above, "
    "deep green felt with a thin cream stitched border, set into a low chunky wooden tray lip with a small wooden foot along the bottom edge, "
    "portrait 3:4 composition, centered, nothing on the felt" + STYLE + MAG)
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print("ok")
