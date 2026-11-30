#!/usr/bin/env python3
"""One-off: add the recipe_shelf category (card face, wax seal, broken seal, shelf board) to prompts.json and the generator. No API calls."""
import json, pathlib
HERE = pathlib.Path(__file__).resolve().parent
P = HERE / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))
MAG = ("flat solid pure magenta #FF00FF background filling every empty pixel with no gradient, no ground and no shadow on it, clean sharp edges")
TAIL = ", flat hand painted game UI art, warm tavern candlelight, soft shading, gold trim, no text, no letters, no numbers, no logos, kid-friendly, original art, "
d["recipe_shelf_subjects"] = {
    "recipe_card_face": ("a vertical aged parchment recipe card with rounded corners and a thin gold rim, an empty round inset in the upper middle for an icon "
                         "with a soft darker parchment ring, and a plain empty darker parchment name plate band across the foot, portrait 2:3, centred with a margin" + TAIL + MAG),
    "recipe_seal": ("a single round red wax seal, intact, glossy deep red wax with a plain raised ring edge and a small empty star-free centre, "
                    "seen from the front, centred, square, large" + TAIL + MAG),
    "recipe_seal_broken": ("a round red wax seal snapped cleanly in two halves with a thin crack gap between them, both halves slightly apart and tilted, "
                           "same glossy deep red wax as an intact seal, seen from the front, centred, square, large" + TAIL + MAG),
    "recipe_shelf_board": ("a wide horizontal wooden shelf board seen straight from the front, warm medium brown planks with a fine grain, a thin gold line along the top edge, "
                           "the same pattern continuing to both left and right edges so it can tile, filling the whole picture edge to edge, no background" + TAIL.rstrip(", ")),
}
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

G = HERE / "generate_patron_art.py"
s = G.read_text(encoding="utf-8")
a = '    "bonds": ("bond_subjects", "bonds", "BondArt.lua", "Bond"),\n'
b = '    "bonds": {"quality": "low", "style_key": "house_style"},\n'
assert s.count(a) == 1 and s.count(b) == 1
s = s.replace(a, a + '    "recipe_shelf": ("recipe_shelf_subjects", "recipe_shelf", "RecipeShelfArt.lua", "Recipe Shelf"),\n')
s = s.replace(b, b + '    "recipe_shelf": {"quality": "medium", "style_key": "house_style", "transparent": True, "opaque": ["recipe_shelf_board"],\n'
              '                     "sizes": {"recipe_card_face": "1024x1536", "recipe_seal": "1024x1024", "recipe_seal_broken": "1024x1024", "recipe_shelf_board": "1536x1024"}},\n')
G.write_text(s, encoding="utf-8")

C = HERE.parent.parent / "src" / "Shared" / "Engine" / "ContentArt.lua"
c = C.read_text(encoding="utf-8")
m = '	bonds        = require(Engine:WaitForChild("BondArt")),'
assert c.count(m) == 1
c = c.replace(m, '	recipe_shelf = require(Engine:WaitForChild("RecipeShelfArt")),    -- recipe_card_face, recipe_seal, recipe_seal_broken, recipe_shelf_board (Recipe Shelf tray)\n' + m)
C.write_text(c, encoding="utf-8")
print("ok")
