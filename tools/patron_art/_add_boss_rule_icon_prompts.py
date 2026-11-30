#!/usr/bin/env python3
"""One-off: add boss_rule_icon_subjects (category `boss_rule_icons`, one per BossRounds id) to prompts.json. No API calls."""
import json
import pathlib

P = pathlib.Path(__file__).resolve().parent / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))

TAIL = (", single centered subject filling about 70 percent of the square frame on flat pure magenta #FF00FF with no "
        "gradient, square composition, blocky painted Roblox tavern style, warm lantern light, painterly, readable at "
        "40 pixels, bold simple shapes, one clear object, no text, no letters, no numbers, no people, kid-friendly")

S = {
    "frozen_hand": "a playing card frozen inside a block of pale blue ice with small icicles",
    "quiet_tavern": "a gold Patron medal with a soft blue ribbon and a small cartoon feather laid across it",
    "short_table": "a small round wooden table with one empty wooden stool pushed out beside it",
    "bouncer": "a stout wooden doorway with a red velvet rope and a gold post",
    "short_notice": "a small round alarm clock with gold bells and a playing card sliding away from it",
    "house_rules": "an open wooden rulebook with a gold ribbon bookmark and a red up arrow",
    "the_tab": "a long paper bill on a small brass spike with a gold coin dropping off it",
    "thin_soup": "a wooden bowl of thin watery soup with a single drifting green leaf",
    "slow_simmer": "a small black cooking pot over a low orange flame with a curl of steam",
    "rowdy_crowd": "two wooden plates bumping together in the air with a few gold sparkles and a playing card flying away",
    "no_repeats": "a round red stop sign with two identical playing cards on it",
    "hearts_are_out": "a red heart suit symbol covered by a wooden board nailed across it",
    "spades_are_out": "a black spade suit symbol covered by a wooden board nailed across it",
    "no_vips": "a golden crown with a red velvet rope barrier across it",
    "empty_pockets": "an empty open brown coin pouch turned inside out with one tiny dust puff",
    "full_table": "a round table crowded with five playing cards laid in a fan",
    "last_chance": "a single gold coin balanced on a thin wooden plank",
    "short_staffed": "one empty wooden stool with an apron hanging on it",
    "diamonds_are_out": "a red diamond suit symbol covered by a wooden board nailed across it",
    "clubs_are_out": "a black club suit symbol covered by a wooden board nailed across it",
    "steep_tab": "a long paper bill unrolling down a flight of wooden steps with a gold coin on it",
    "thin_chips": "a stack of blue poker chips squeezed thin with a small red down arrow",
    "flat_mult": "a red multiplier cross symbol squashed flat with a small red down arrow",
    "double_tab": "two paper bills stacked together with a gold coin",
    "lights_out": "a dark hanging lantern with its flame blown out and a thin curl of smoke",
    "quick_service": "a silver serving dome with a small lightning bolt and speed lines",
    "stale_bread": "a hard dry loaf of bread with crumbs and cracks",
    "one_at_a_time": "a single playing card standing alone on a small wooden tray",
    "big_tab": "a very long paper bill rolled up like a big scroll with a gold coin",
    "wild_crowd": "three wooden plates and bowls tumbling through the air with a playing card whirling among them",
    "empty_handed": "an open empty wooden tray with a small dust puff above it",
    "everythings_out": "a round wooden Closed sign shape with a plain red X and a small chain",
    "four_top": "a square wooden table with exactly four wooden chairs around it",
    "slow_night": "a crescent moon with a small sleeping candle and a drifting playing card",
    "house_minimum": "a small wooden tavern sign with a gold coin and a red up arrow",
    "picked_over": "a nearly empty wooden bowl with a single red heart and a few scattered crumbs",
    "rushed_order": "a small hourglass with sand running fast and a paper order slip",
    "bare_bones": "a cartoon fish skeleton on a plain wooden plate",
    "sleepy_cook": "a tall white chef hat tilted over a small pillow with a sleeping moon",
    "cold_start": "a small iron stove with blue frost on it and no flame",
    "pair_patrol": "a gold star badge with a single lone playing card on it",
    "heavy_hands": "a heavy iron weight with a chain and a playing card under it",
    "quiet_corner": "a small wooden stool in the corner of the room with a cobweb",
    "picky_eater": "a wooden fork and spoon crossed with a small red no-go ring",
    "crowded_counter": "a pile of many stacked wooden bowls and plates on a small wooden shelf, no character, no face",
    "penny_wise": "a brown coin pouch tied shut with a bright padlock",
}
d["boss_rule_icon_subjects"] = {k: v + TAIL for k, v in S.items()}
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print("boss_rule_icon_subjects:", len(S))
