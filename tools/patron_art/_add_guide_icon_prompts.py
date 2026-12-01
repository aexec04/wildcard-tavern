#!/usr/bin/env python3
"""One-off: add guide_icon_subjects (category `guide_icons`: the How to Play guide pictures) to prompts.json. No generation, no
API calls. Generating costs credits: run `generate_patron_art.py generate -c guide_icons` (the user has standing permission)."""
import json
import pathlib

P = pathlib.Path(__file__).resolve().parent / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))

TAIL = (", single centered subject filling about 80 percent of the frame on flat pure magenta #FF00FF with no "
        "gradient, blocky painted Roblox tavern style, warm lantern light, painterly, readable at 64 pixels, "
        "bold simple shapes, thick dark outline, no text, no letters, no numbers, no people, kid-friendly")

SUBJECTS = {
    "skip_plate": "a wide horizontal wooden sign plate with brass corner rivets and a brass rim, a bold gold forward arrow pointing right on its right side, the left half plain smooth wood left empty",
    "tag_tip_jar": "a glass tip jar filled with shiny gold coins with a few coins spilling out beside it",
    "tag_on_the_house": "a small round wooden stool with a gold ribbon bow and a small wrapped gift box on top, a welcome gift",
    "tag_sale_day": "a brown paper price tag on a string with a bold red down arrow and a gold coin",
    "counter_reroll": "one big gold coin with two curved green arrows chasing each other in a circle around it",
    "counter_next": "a sturdy wooden tavern door standing slightly open with warm golden light spilling out and a small hanging lantern beside it",
}
d["guide_icon_subjects"] = {k: v + TAIL for k, v in SUBJECTS.items()}
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print("guide_icon_subjects:", len(d["guide_icon_subjects"]))
