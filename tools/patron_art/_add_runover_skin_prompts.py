#!/usr/bin/env python3
"""One-off: add the Run Over skin prompts (per Card Set pieces) and register the category runover_skin. No API calls.
Pieces are painted on flat magenta and cut out; the two icon sheets are cut into single icons by tools/runover_skin_cut.py (ids <set>__icon_<name>)."""
import json, pathlib
HERE = pathlib.Path(__file__).resolve().parent
P = HERE / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))
d["runover_skin_style"] = ("Edit the reference image. Redraw ONE user interface piece from it in exactly the same hand-painted blocky Roblox tavern style, "
                           "same palette, same materials, same lighting, thick clean outline, painterly. Original art, kid-friendly, no letters, no numbers, "
                           "no words, no text, nothing written. Flat front view, no perspective")
MAG = ", on a flat solid pure magenta #FF00FF background with no gradient and no shadow on it, clean sharp edges, the piece centred with generous margin"
THEMES = {
    "winter_evening": ("frozen ice tavern: dark navy slate wood, bright blue ice crystals, silver blue metal trim, snow caps on top edges, small gold diamond accents",
                       "a snowflake"),
}
PIECES = {
    "frame": "a wide landscape ornate UI panel frame: only the thick border is drawn, a plain even border bar along all four sides with big ice crystal clusters and icicles at the four corners and snow resting on the top edge, no crest, the whole inside of the frame is empty flat magenta, border thickness about one tenth of the height",
    "crest": "one small symmetric crest ornament that sits on top of a panel, a large {motif} in the centre with a low carved wing shaped bar spreading left and right, wide and flat",
    "banner": "a wide slim header banner plate, dark navy panel with ornate trimmed ends and a small gold diamond ornament near each end, snow cap on top edge, completely empty so a title can be placed on it, plain even middle",
    "facts": "a tall dark panel plate with a thin trimmed border and four small corner ornaments, flat dark surface inside with a very subtle texture, completely empty, plain even sides so it can be stretched",
    "inset": "a dark inset panel plate, a deep recessed dark navy panel with a thin bright trim line and small corner ornaments, completely empty and plain inside, even sides so it can be stretched",
    "ribbon": "a section heading ribbon plate, a short wide dark navy ribbon with curled swallow tail ends and a small {motif} ornament at the left end and a snow cap along the top, completely empty so a word can be placed on it",
    "pill": "a wide slim pill shaped plate in warm bronze and gold with a soft inner highlight and a thin dark edge, completely empty, even middle so it can be stretched",
    "btn_primary": "a wide glowing bright cyan ice button plate in an ornate gold frame with a small {motif} on top centre and snowy crystal tips at both ends, completely empty with no words",
    "btn_secondary": "a wide dark blue ice button plate with a bright silver blue bevelled border and small crystal corners, snow on the top edge, completely empty with no words, plain even middle so it can be stretched",
    "icons_facts": "a sheet of exactly eight separate small icons in a 4 columns by 2 rows grid with wide gaps, each in glossy gold on transparent, simple chunky shapes: row one a star, a trophy cup, a stack of gold coins, a closed book; row two a winding road, a white pipped die, two playing cards fanned, a light bulb",
    "icons_btns": "a sheet of exactly eight separate small icons in a 4 columns by 2 rows grid with wide gaps, chunky simple shapes: row one in white and pale blue an upload arrow leaving a tray, two crossed swords, a ribbon medal badge, a single playing card; row two a person with a plus sign in white and pale blue, then in gold a fanned hand of cards, a winding road, a sparkle star",
}
subs = {}
for sid, (theme, motif) in THEMES.items():
    for k, t in PIECES.items():
        subs["%s__%s" % (sid, k)] = t.replace("{motif}", motif) + ", theme: " + theme + MAG
ICONS = ["star", "trophy", "coins", "book", "road", "dice", "cards", "bulb", "share", "swords", "medal", "card", "invite", "fan", "road2", "sparkle"]
for sid in THEMES:
    for n in ICONS:
        subs["%s__icon_%s" % (sid, n)] = "cut from the icon sheets by tools/runover_skin_cut.py (upload only, do not generate)"
d["runover_skin_subjects"] = subs
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
G = HERE / "generate_patron_art.py"
s = G.read_text(encoding="utf-8")
if '"runover_skin"' not in s:
    s = s.replace('    "concept_t_faces": ("ctf_subjects",',
                  '    "runover_skin": ("runover_skin_subjects", "runover_skin", "RunOverSkinArt.lua", "Run Over skin"),\n    "concept_t_faces": ("ctf_subjects",', 1)
    opt = ('    # Run Over skin per Card Set (keys <setid>__<piece>): edits of the Ice Run Over target, cut from magenta, medium quality.\n'
           '    "runover_skin": {"quality": "medium", "style_key": "runover_skin_style", "transparent": True, "size": "1536x1024",\n'
           '                     "references": dict((_s + "__" + _p, "art-wip/runover_ref_ice.png") for _s in ("winter_evening",) for _p in ("frame", "crest", "banner", "facts", "inset", "ribbon", "pill", "btn_primary", "btn_secondary", "icons_facts", "icons_btns"))},\n')
    s = s.replace('    "concept_t_faces": {"quality": "low",', opt + '    "concept_t_faces": {"quality": "low",', 1)
    G.write_text(s, encoding="utf-8")
print("ok", len(subs))
