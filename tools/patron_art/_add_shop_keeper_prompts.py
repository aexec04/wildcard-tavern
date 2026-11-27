#!/usr/bin/env python3
"""One-off: add the Roblox avatar style shopkeeper (shop_keeper_behind / shop_keeper_wave) to prompts.json. No API calls.
Generate with the Patron style block: --style style, behind from a Patron portrait reference, wave from the new behind."""
import json, pathlib
P = pathlib.Path(__file__).resolve().parent / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))
MAG = ("flat solid pure magenta #FF00FF background filling every empty pixel with no gradient, no ground and no shadow on it, "
       "clean sharp edges, no tavern background")
KEEPER = ("a friendly tavern innkeeper, a Roblox avatar character with a cylindrical head, a simple smiley face, short brown hair and a trimmed brown beard, "
          "a cream apron over a rolled-sleeve warm red shirt and brown vest, smooth matte-plastic skin, exactly two blocky arms with plain rectangular hands, ")
d["shop_scene_subjects"]["shop_keeper_behind"] = (KEEPER + "both hands resting flat on a counter in front of him, shown from the waist up, large, facing the viewer, "
    "portrait 3:4 composition, centered with a generous margin, the same soft painted shading and finish as the reference Patron portrait, " + MAG)
d["shop_scene_subjects"]["shop_keeper_wave"] = ("the same innkeeper, same face, same hair, same beard, same apron, shirt and vest, same Roblox avatar style and finish as the reference image, "
    "only change: his right hand is raised in a small friendly wave and his left hand rests on the counter, everything else identical, "
    "portrait 3:4 composition, " + MAG)
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print("ok")
