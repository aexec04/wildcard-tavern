#!/usr/bin/env python3
"""One-off: add guide_pick_subjects (category `guide_picks`: 32 square painted icons for the How to Play guide) to prompts.json. No generation,
no API calls. Generating costs credits: run `generate_patron_art.py generate -c guide_picks` (the user has standing permission).
Keys: topic_<topic id> (ids from GuideTopics.lua), step_<key> (First Night steps), finder_<id> (ids from GuideFinder.lua)."""
import json
import pathlib

P = pathlib.Path(__file__).resolve().parent / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))

TAIL = (", single centered subject filling about 80 percent of the frame on flat pure magenta #FF00FF with no gradient, blocky painted Roblox "
        "tavern style, warm lantern light, painterly, readable at 48 pixels, bold simple shapes, thick dark outline, no text, no letters, "
        "no numbers, no logos, no real brands, no people, kid-friendly")

SUBJECTS = {
    # topic medallions: one per GuideTopics id
    "topic_basics": "a round wooden medallion with a brass rim showing a fan of three playing cards in front of a small gold coin",
    "topic_firstnight": "a tall lit candle with a warm flame standing in front of one playing card",
    "topic_hands": "five playing cards fanned out in a neat row with a small gold ribbon rosette on top",
    "topic_scoringmath": "a bold gold multiplication sign between a blue chip token and a red flame token, no numbers",
    "topic_garnishes": "a glowing glass spice jar with a cork lid and golden sparkles floating above it",
    "topic_specials": "one playing card glowing with a bright star and a trail of stardust",
    "topic_stamps": "a wooden handled brass stamp pressing a glowing gold seal onto a playing card",
    "topic_marks": "a playing card with a bold red wax seal and a small brass tag on a string",
    "topic_patrons": "a friendly steaming pottery cup on a saucer beside a small round wooden stool",
    "topic_recipes": "an open old recipe book with a small steaming cooking pot sitting on top",
    "topic_counter": "a brass service bell on a wooden shop counter with a gold coin beside it",
    "topic_boss": "a golden crown sitting above a heavy iron-bound wooden door with a glowing red lantern",
    "topic_tags": "a brown paper tag on a string beside a small wrapped gift box with a gold bow",
    "topic_controls": "a round brass button with a bold gold play triangle on it beside a small wooden dial",
    # First Night steps
    "step_deal": "a deck of playing cards with one card sliding off the top, painted warm card back with a gold diamond pattern",
    "step_pick": "a single playing card lifted up above a row of cards with a glowing golden fingertip pointing at it",
    "step_play": "a big round green button with a bold white play triangle, set in a brass ring",
    "step_score": "a burst of golden sparkles around a glowing gold star over a playing card",
    "step_shop": "a stack of shiny gold coins with a few more coins beside it",
    "step_next": "a crescent moon above a small tavern door with a warm glowing window",
    # finder icons: ids from GuideFinder.lua
    "finder_play": "a hand of five playing cards fanned out with one card raised and a small question mark made of golden light",
    "finder_garnish": "a glowing glass spice jar with a cork lid and a small green herb sprig beside it",
    "finder_lose": "a single playing card face down with a small dark storm cloud above it and a drooping candle flame",
    "finder_patrons": "a friendly steaming pottery cup on a saucer with a small gold star above it",
    "finder_skip": "a bold gold double arrow pointing right on a wooden sign plate",
    "finder_counter": "a brass service bell on a wooden shop counter",
    "finder_mult": "a bold red flame token with a big gold multiplication sign beside it, no numbers",
    "finder_tips": "a glass tip jar overflowing with shiny gold coins",
    "finder_recipes": "an old rolled parchment scroll tied with a red ribbon and a small wax seal",
    "finder_boss": "a golden crown with red jewels sitting on a dark stone pedestal",
    "finder_stamps": "a wooden handled brass stamp with a glowing gold seal print beside it",
    "finder_controls": "a round brass button with a gold play triangle and a smaller round brass button with a bold curved arrow",
}
assert len(SUBJECTS) == 32
d["guide_pick_subjects"] = {k: v + TAIL for k, v in SUBJECTS.items()}
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print("guide_pick_subjects:", len(d["guide_pick_subjects"]))
