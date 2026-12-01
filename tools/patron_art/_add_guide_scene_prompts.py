#!/usr/bin/env python3
"""One-off: add guide_scene_subjects (category `guide_scenes`: one wide banner per How to Play topic) to prompts.json. No generation,
no API calls. Generating costs credits: run `generate_patron_art.py generate -c guide_scenes` (the user has standing permission).
Keys match the topic ids in src/Shared/Engine/GuideTopics.lua."""
import json
import pathlib

P = pathlib.Path(__file__).resolve().parent / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))

HEAD = ("Wide panoramic banner illustration, the whole scene painted inside the middle horizontal band of the canvas (about 3 to 1 "
        "wide), with the top and bottom fifth of the canvas left as plain soft dark wood shadow so it can be cropped, ")
TAIL = (", cozy warm tavern, painterly, warm amber lantern light, rich wood tones, soft brushwork, bold readable shapes, "
        "no text, no letters, no numbers, no logos, no real brands, no famous characters, kid-friendly, no frame or border")

SUBJECTS = {
    "basics": "a tavern table seen from above at a slight angle with a fan of playing cards, a small stack of gold coins, a lit candle and a wooden score tally board, welcoming and simple",
    "hands": "five playing cards fanned in a neat row on a worn wooden bar top, a small brass trophy cup and a gold ribbon rosette beside them, a lantern glowing behind",
    "garnishes": "a cook's hand sprinkling glowing golden spice over a playing card lying on a wooden bar, sparkles drifting in the air, small spice jars and a wooden spoon nearby",
    "specials": "a magician-style tavern keeper's hand holding up one glowing playing card that trails stardust, a velvet cloth and a few small curiosities on the bar, a warm lantern behind",
    "stamps": "a big wooden handled brass stamp pressing a glowing gold seal onto a playing card on a bar top, a small ink pad and a few stamped cards beside it",
    "marks": "a playing card with a bold painted red wax seal and a small brass tag on a string, resting on a bar top beside a candle and a bundle of ribbons",
    "patrons": "a row of colorful friendly tavern regulars sitting on stools along a long wooden bar, a knight, a cheerful cook, a hooded traveler, a bard and a round baker, each different, lanterns glowing above",
    "recipes": "an open old recipe book on a wooden bar with a steaming cooking pot, a ladle, hanging herbs and jars of colorful ingredients, three playing cards tucked in the pages",
    "counter": "the long wooden shop counter of a tavern with a brass coin bell, a glass tip jar of gold coins, a small rack of playing card packs and a welcoming shopkeeper's lantern",
    "boss": "a hulking friendly-but-stern bouncer silhouette with folded arms filling a tavern doorway under a glowing red lantern, a heavy wooden door and stone steps, dramatic warm light from inside",
    "tags": "a bar top with a row of small paper tags on strings in different colors beside a tip jar, a wrapped gift box and a brass signpost arrow pointing onward",
    "controls": "a pair of hands on a wooden bar top holding a fan of playing cards, a brass bell to ring, a small wooden dial and lanterns, showing play and discard choices without any writing",
}
d["guide_scene_subjects"] = {k: HEAD + v + TAIL for k, v in SUBJECTS.items()}
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print("guide_scene_subjects:", len(d["guide_scene_subjects"]))
