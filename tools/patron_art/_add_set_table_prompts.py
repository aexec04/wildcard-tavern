#!/usr/bin/env python3
"""One-off: add a distinct painted play table and boss table per Card Set (table_scene_subjects). No API calls."""
import json, pathlib
P = pathlib.Path(__file__).resolve().parent / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))
END = (", painted not photographic, same painted warm tavern style as the classic tavern art, wide 3:2 composition, original art, no text, no letters, "
       "no numbers, no logos, no user interface, no cards, no people, no characters, no bottles, no glasses, no weapons, kid-friendly")
PLAY = "the same layout and camera as the reference picture, but the room and the table are completely different: "
SETS = {
    "dune_market": ("a sunlit desert bazaar tent with striped sand coloured canvas, hanging brass lanterns, woven rugs and clay pots at the sides, a round table with a sandy tan canvas felt and a thick carved acacia wood rail with brass studs",
                    "the same desert bazaar at dusk, much darker with a deep vignette and a faint red glow at the edges, canvas shadows, one brass lantern, the felt centre empty and calm"),
    "marsh_lanterns": ("a misty swamp boardwalk pavilion on stilts, mossy planks, hanging glowing paper lanterns, reeds and lily pads at the sides, a round table with a deep green moss felt and a twisted driftwood rail",
                       "the same swamp pavilion in thick fog, much darker with a deep vignette and a faint red glow at the edges, dim lanterns, the felt centre empty and calm"),
    "harbor_lights": ("a wooden harbor pier at twilight, rope coils, hanging ship lanterns, crates and a distant sailboat mast at the sides, a table with a navy blue felt and a thick rope wrapped rail",
                      "the same harbor pier at night, much darker with a deep vignette and a faint red glow at the edges, a storm sky, the felt centre empty and calm"),
    "summit_camp": ("a cosy mountain camp on a rocky ledge at dusk, a canvas tent, a small campfire glow, pine trees and snowy peaks behind, a round table with a slate grey felt and a thick rough pine log rail",
                    "the same mountain camp in a blizzard at night, much darker with a deep vignette and a faint red glow at the edges, the felt centre empty and calm"),
    "meadow_picnic": ("a sunny flower meadow with a picnic, a checked cloth, wicker baskets, wildflowers and butterflies at the sides, a soft blue sky, a round table with a fresh meadow green felt and a woven wicker rail, no second table anywhere",
                      "the same meadow at sunset under storm clouds, much darker with a deep vignette and a faint red glow at the edges, wilted flowers, the felt centre empty and calm"),
    "riverside_evening": ("a quiet riverside deck at evening, willow trees, a calm river with reflections, hanging fairy lights, a small rowboat at the side, a round table with a deep teal felt and a smooth river stone and dark wood rail",
                          "the same riverside at night, much darker with a deep vignette and a faint red glow at the edges, rippling dark water, the felt centre empty and calm"),
    "festival_night": ("a lively night festival street, strings of bright paper lanterns, bunting flags, a little striped stall at the side, warm orange glow, a round table with a bright red felt and a painted striped wood rail",
                       "the same festival street after the crowd left, much darker with a deep vignette and a faint red glow at the edges, a few dim lanterns, the felt centre empty and calm"),
    "closing_time": ("a tavern after hours with chairs on the counter, a banked fireplace with orange embers, dim lamps, brooms and barrels at the sides, a round table with a dark plum felt and a worn dark oak rail",
                     "the same tavern with only embers lit, much darker with a deep vignette and a faint red glow at the edges, the felt centre empty and calm"),
}
for sid, (play, boss) in SETS.items():
    d["table_scene_subjects"]["theme_%s_play" % sid] = PLAY + play + ", nothing on the felt, a large empty oval table filling the lower half of the picture" + END
    d["table_scene_subjects"]["theme_%s_boss" % sid] = boss + ", a large oval table in front, nothing on the felt" + END
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print("ok", len(SETS) * 2)
