#!/usr/bin/env python3
"""One-off: add strongbox_scene_subjects (category `strongbox_scenes`: four painted full-bleed rooms behind The Strongbox pages, Rewards, Daily,
Quests and Season) to prompts.json. No generation, no API calls. Generating costs credits: run
`generate_patron_art.py generate -c strongbox_scenes` (the user has standing permission).
Keys match Engine/StrongboxSceneLayout.lua (TABS[...].key). The prop positions named in each prompt are the SAME fractions the layout module
uses (content rects), so a regenerated room keeps its props where the UI expects them."""
import json
import pathlib

P = pathlib.Path(__file__).resolve().parent / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))

HEAD = ("the same warm timber-framed tavern as the main room, a back room of The Strongbox seen straight on and flat (no perspective skew), "
        "filling the whole 3:2 frame edge to edge with no black bars, wall and floor painted all the way to every edge, dark vignette corners, "
        "warm lantern light from both sides, calm low contrast. ")
TAIL = (" Every flat area named above is completely EMPTY so interface can be placed on it, no coins or items lying on the empty areas, "
        "no people, no characters, no text, no letters, no numbers, no logos, no frame or border. Style: blocky painted Roblox tavern style, "
        "chunky shapes, painted texture, matte, calm, low contrast, soft warm light, warm dark wood palette, original art, kid-friendly.")

SUBJECTS = {
    "strongbox_rewards": (
        "The vault room of the tavern strongbox: arched stone and dark timber walls, a stone floor. In the CENTRE, filling about 60 percent of the width "
        "(from 20 to 80 percent across) and from 15 to 90 percent of the height, one tall dark-wood shelving unit with iron brackets and five wide, "
        "evenly spaced, plain flat shelf boards, each board a clear empty ledge. On the LEFT edge a stack of two iron-bound wooden chests and a small "
        "ledger desk with a closed blank book and a quill. On the RIGHT edge another iron-bound chest, a hanging brass lantern and a row of empty "
        "leather reward pouches hanging from wall pegs."),
    "strongbox_daily": (
        "The tavern bar wall with a calendar: dark plaster and timber, a long wooden bar top along the bottom. In the CENTRE, from 12 to 88 percent "
        "across and from 28 to 76 percent of the height, one big wooden day board, a wide plank board with a brass trim, seven equal tall empty "
        "recessed slots in a row like a week calendar, with a small brass hook above each slot. On the far RIGHT of the wall a single plump leather "
        "coin pouch hangs from a peg by its cord. On the LEFT a lit candle in a brass holder and a small hourglass on the bar top."),
    "strongbox_quests": (
        "The tavern quest notice board wall: plaster and dark timber, a plank floor. In the CENTRE, from 22 to 78 percent across and from 12 to 90 "
        "percent of the height, one large cork notice board in a thick dark wood frame, on it three wide empty cream parchment notices stacked in a "
        "column, each pinned with a red pin at its top corners, with clear flat space on every notice and a clear flat strip across the top of the "
        "board. To the RIGHT of the board a lit candle in a brass holder on a small shelf, to the LEFT a hanging brass lantern and a rolled blank scroll."),
    "strongbox_season": (
        "The grand banner hall of the tavern: a high timber-framed hall, deep crimson and gold cloth banners hanging from a dark wooden rail along "
        "the top of the wall, the banners left blank. Along the lower middle, from 4 to 96 percent across and from 30 to 92 percent of the height, "
        "one very long dark wooden reward-track table with a brass edge, its long top a clear flat empty surface, with a row of small empty brass "
        "stands along the back edge. Wooden pillars at both ends, warm lanterns hanging from the beams."),
}
d["strongbox_scene_subjects"] = {k: HEAD + v + TAIL for k, v in SUBJECTS.items()}
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print("strongbox_scene_subjects:", len(d["strongbox_scene_subjects"]))
