#!/usr/bin/env python3
"""One-off: add the extra shop_keeper pose prompts (present, shrug, wink, thumbs, lean, lookLeft, lookRight)
to prompts.json and register their size and reference in generate_patron_art.py. No API calls."""
import json, pathlib
HERE = pathlib.Path(__file__).resolve().parent
P = HERE / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))
MAG = ("flat solid pure magenta #FF00FF background filling every empty pixel with no gradient, no ground and no shadow on it, "
       "clean sharp edges, no tavern background")
BASE = ("the same innkeeper, same face, same hair, same beard, same apron, shirt and vest, same Roblox avatar style, same size and framing, "
        "same wooden plank baked in at the bottom edge and same finish as the reference image, shown from the waist up, exactly two blocky arms, no text, ")
POSES = {
    "present": "one hand holds a small blank card out toward the viewer's right, the other hand rests on the counter",
    "shrug": "both palms turned up, shoulders raised, a gentle smile",
    "wink": "one eye closed in a wink, a small grin, one hand giving a thumbs up",
    "thumbs": "a big smile, one hand giving a clear thumbs up, other hand on the counter",
    "lean": "leaning forward over the counter, eyebrows raised, both hands on the counter",
    "lookLeft": "standing as in the reference, both hands on the counter, head and eyes turned to the viewer's left",
    "lookRight": "standing as in the reference, both hands on the counter, head and eyes turned to the viewer's right",
}
for k, v in POSES.items():
    d["shop_scene_subjects"]["shop_keeper_" + k] = BASE + "only change: " + v + ", portrait 3:4 composition, " + MAG
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

G = HERE / "generate_patron_art.py"
s = G.read_text(encoding="utf-8")
a = '"shop_keeper_behind": "1024x1536", '
b = '"references": {"shop_keeper_behind": "art-wip/patrons/the_regular.png", '
assert s.count(a) == 1 and s.count(b) == 1
s = s.replace(a, a + "".join('"shop_keeper_%s": "1024x1536", ' % n for n in POSES))
s = s.replace(b, b + "".join('"shop_keeper_%s": "art-wip/shop_scene/shop_keeper_behind.png", ' % n for n in POSES))
G.write_text(s, encoding="utf-8")
print("ok")
