#!/usr/bin/env python3
"""One-off: reword shop_counter_props_golden_gala so the ledger and bell match the palace marble counter. No API calls."""
import json, pathlib
P = pathlib.Path(__file__).resolve().parent / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))
k = "shop_counter_props_golden_gala"
old = d["shop_scene_subjects"][k]
STYLE = old[old.index(", keep exactly"):]
d["shop_scene_subjects"][k] = (
    "repaint the props to sit inside a palace gala marble counter: the ledger book cover is the same warm ivory marble as the counter, "
    "with soft honey and grey veining, a slightly glossy polish, thin gold corners and clasp, the page edges warm cream; the bell is warm "
    "polished gold with a soft amber glow and a faint reflection of the same marble, not a flat lemon yellow; the cup is the same warm ivory marble "
    "with gold bands; the candle is warm ivory wax in a gold candelabra holder; all four lit from the upper centre by one warm chandelier light, "
    "with a darker warm shaded underside on the lower right of each prop and a soft painted contact shade at the base, no hard white highlights, "
    "colors slightly warmer and a little less bright than the reference so they sit in the room" + STYLE)
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print("ok")
