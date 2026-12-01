#!/usr/bin/env python3
"""One-off: add card_face_subjects (category `card_faces`: illustrated card faces per Card Set) to prompts.json. No generation, no API calls.
Generating costs credits: run `generate_patron_art.py generate -c card_faces --set meadow_picnic` (the pilot; the user has standing permission).

Per Card Set: 12 images, ids "<setId>__<piece>":
  frame                      1024x1536, opaque: the empty card face, aged themed paper with an illustrated border and corner flourishes (no text)
  ace_spades/hearts/diamonds/clubs   1024x1024, cut out from magenta: the large Ace ornament of that suit
  court_j / court_q / court_k        1024x1536, cut out from magenta: the Jack, Queen and King of the set
  pip_spades/hearts/diamonds/clubs   1024x1024, cut out from magenta: one small painted pip for number cards
Rank and suit indices stay LIVE TEXT in the corners (Client/SetCardFaceLayers), so a wrong rank can never be baked into a picture.
Meadow Picnic is the pilot; every other set is listed in card_face_held_sets (not generated unless asked: --set <id> or --include-held).
The pieces of one set share a SET block (theme, palette, ink colours), so they read as one deck."""
import json
import pathlib

P = pathlib.Path(__file__).resolve().parent / "prompts.json"
d = json.loads(P.read_text(encoding="utf-8"))

STYLE = ("Hand-illustrated antique playing card artwork, storybook ink and watercolour: confident dark ink linework, soft watercolour washes, "
         "visible paper grain and fine engraved hatching, rich small detail, flat front-on view. It must clearly read as a drawn and painted "
         "illustration like an old hand-coloured engraved playing card, NOT a 3D render, NOT blocky or chunky, NOT a photograph, NOT a plain "
         "colour tint. Original art, kid-friendly, no text, no letters, no numbers, no logos, no watermark, no signature")
d["card_face_style"] = STYLE

MAGENTA = ("on a flat solid pure magenta #FF00FF background with no gradient and no shadow on it, clean sharp edges, "
           "the artwork itself contains no magenta and no hot pink anywhere")

SUITS = {
    "spades": ("Spades", "a pointed spade shape (an upside-down heart with a short stem and a small flared foot)", "dark"),
    "hearts": ("Hearts", "a heart shape", "red"),
    "diamonds": ("Diamonds", "a diamond shape (a square standing on its point)", "red"),
    "clubs": ("Clubs", "a club shape (three round lobes on a short stem)", "dark"),
}
COURTS = {"j": "Jack", "q": "Queen", "k": "King"}

# set id -> dict(name, theme, paper, palette, dark, red, border, corners, ace{suit}, court{j,q,k}, pip)
SETS = {
    "meadow_picnic": dict(
        name="Meadow Picnic",
        theme="a sunny wildflower meadow picnic",
        paper="warm cream, slightly sun-yellowed",
        palette="sage and leaf green, butter gold and warm cream, with small touches of poppy red, lavender purple and daisy white",
        dark="deep forest green-black ink", red="poppy red",
        border="a twining vine of small leaves, tiny daisies and lavender sprigs between a thin gold rule and a thin green rule, with tiny gold dots",
        corners="wildflower bouquets of daisies, lavender stalks, poppies and curling vines, with a tiny butterfly in one corner",
        ace=dict(
            spades="the spade is built from overlapping meadow leaves and ferns, a white daisy at the centre of its belly and a sprig of lavender as its stem, a few tiny gold stars of pollen",
            hearts="the heart is a lush bouquet of poppies and cream roses tied with a ribbon, a bee hovering beside it",
            diamonds="the diamond is a red and cream gingham picnic cloth shape ringed with strawberries, daisies and curling vines",
            clubs="the three lobes are three clover leaves with a four-leaf clover at the centre, dewdrops on the leaves and a small ladybird"),
        court=dict(
            j="a cheerful young gardener with a straw hat and a daisy behind the ear, a moss-green waistcoat, holding a little watering can, a few wildflowers at his feet",
            q="a warm smiling meadow queen with a flowing crown of daisies, a lavender and gold gown, holding a sprig of lavender, butterflies near her shoulder",
            k="a friendly bearded meadow king with a crown of golden wheat and sunflowers, a moss-green and gold robe, holding a wooden garden trowel as a sceptre"),
        pip="a tiny leaf and a tiny daisy tucked at its edge"),
    "winter_evening": dict(
        name="Frosted Garden",
        theme="a frost-covered garden at dusk",
        paper="cool pale blue-white parchment",
        palette="ice blue, silver and pale violet with deep navy ink and small touches of holly red",
        dark="deep navy ink", red="holly-berry red",
        border="frosted vines, snowdrops and frozen leaves between a thin silver rule and a thin blue rule, with tiny ice sparkles",
        corners="snowflake and frosted fern flourishes with snowdrop blossoms",
        ace=dict(
            spades="the spade is built from frosted holly leaves and ferns with glittering ice along its edges",
            hearts="the heart is a clear ice-glass heart wrapped in snowdrops and holly berries",
            diamonds="the diamond is a faceted ice crystal gem with frost ferns growing across it",
            clubs="the three lobes are frosted evergreen sprigs dusted with snow, with a small icicle fringe"),
        court=dict(
            j="a garden apprentice in a woolly hat and scarf holding a small frosted lantern",
            q="a calm frost queen with a snowflake crown and a pale blue gown trimmed with white fur",
            k="a gentle ice king with a crown of icicles, a snow-white beard and a staff topped with a snowflake"),
        pip="a tiny frost sparkle at its edge"),
    "festival_night": dict(
        name="Mountain Festival",
        theme="a lantern-lit mountain village festival",
        paper="warm peach parchment",
        palette="orange, lantern crimson and gold with deep brown ink",
        dark="deep brown-indigo ink", red="lantern crimson",
        border="a string of small paper lanterns and bunting flags between a thin gold rule and a thin orange rule",
        corners="paper lanterns, ribbon streamers and small firework bursts",
        ace=dict(
            spades="the spade is built from overlapping festival banners with a mountain peak in its belly",
            hearts="the heart is a glowing heart-shaped paper lantern with ribbons and tassels",
            diamonds="the diamond is a festival kite covered in small firework bursts",
            clubs="the three lobes are three round paper lanterns hanging from a short pole"),
        court=dict(
            j="a village drummer boy in a festival tunic with a small drum and a ribbon headband",
            q="a festival queen with a crown of small lanterns and long ribbon streamers",
            k="a festival king with a golden crown holding a tall banner pole with a pennant"),
        pip="a tiny ribbon tassel at its edge"),
    "closing_time": dict(
        name="Closing Time",
        theme="the last orders of a cosy tavern night",
        paper="aged brown parchment",
        palette="amber, deep brown and candle gold with muted teal",
        dark="dark walnut-brown ink", red="deep brick red",
        border="hanging keys, candles and small tavern sign scrolls between a thin brass rule and a thin brown rule",
        corners="a small lantern, a crescent moon and a ring of keys",
        ace=dict(
            spades="the spade is built from an old tavern lantern and crossed keys with a crescent moon in its belly",
            hearts="the heart is a glowing heart of candlelight in a brass candle holder with dripping wax",
            diamonds="the diamond is a brass tavern sign shape with a crescent moon and a few stars",
            clubs="the three lobes are three crescent moons around a small hanging lantern"),
        court=dict(
            j="a sleepy tavern boy with a broom and a small candle",
            q="the friendly innkeeper in an apron holding a lantern and a ring of keys",
            k="a tavern keeper king in a nightcap crown with a big ring of keys at his belt"),
        pip="a tiny candle flame at its edge"),
    "golden_gala": dict(
        name="Golden Gala",
        theme="a grand palace gala",
        paper="ivory gold parchment",
        palette="burnished gold, ivory and deep burgundy with black ink",
        dark="black-brown ink", red="deep burgundy red",
        border="baroque gold filigree, laurel leaves and tiny pearls between two thin gold rules",
        corners="gilded acanthus scrolls and small stars",
        ace=dict(
            spades="the spade is an ornamental gilded spade of acanthus and laurel with a starburst in its belly",
            hearts="the heart is a gilded heart set with pearls and tied with a ribbon",
            diamonds="the diamond is a faceted jewel on gilded filigree",
            clubs="the three lobes are three laurel wreaths with small gold stars"),
        court=dict(
            j="a palace page in a gold-trimmed tunic holding a long trumpet",
            q="a gala queen with a pearl crown holding a feathered fan",
            k="a gala king with an ornate golden crown and a jewelled sceptre"),
        pip="a tiny gold flourish at its edge"),
    "riverside_evening": dict(
        name="Riverside Evening",
        theme="a calm river at dusk",
        paper="soft aqua parchment",
        palette="teal, dusk violet, reed green and silver",
        dark="deep teal-black ink", red="sunset coral red",
        border="flowing waves, reeds, cattails and small water lilies between a thin teal rule and a thin silver rule",
        corners="dragonflies, reeds, lily pads and curling waves",
        ace=dict(
            spades="the spade is built from reed leaves and cattails",
            hearts="the heart is a ring of water lilies in bloom",
            diamonds="the diamond is rippling river water with a moon reflected in it",
            clubs="the three lobes are three lily pads with a dragonfly on one"),
        court=dict(
            j="a river boy with a fishing rod and a little paper boat",
            q="a river queen with a water lily crown holding a small lantern",
            k="a river king with a crown of reeds holding a wooden oar as a sceptre"),
        pip="a tiny water ripple at its edge"),
    "summit_camp": dict(
        name="Summit Camp",
        theme="a mountain camp high above the clouds",
        paper="pale grey-blue stone paper",
        palette="slate blue, pine green, ember orange and snow white",
        dark="deep slate-blue ink", red="ember red",
        border="pine branches, a twisted rope and tiny mountain peaks between a thin slate rule and a thin white rule",
        corners="pine boughs with cones, a tiny tent and a snow-capped peak",
        ace=dict(
            spades="the spade is built from tall pine trees with a snowy mountain peak in its belly",
            hearts="the heart is a campfire heart of flames bound with rope",
            diamonds="the diamond is a faceted mountain crystal with a small peak inside it",
            clubs="the three lobes are three pine cones on a short branch"),
        court=dict(
            j="a young scout with a backpack and a small pennant",
            q="a mountain guide queen with a coil of rope and a lantern",
            k="a summit king in a fur-trimmed cloak holding an ice axe as a sceptre"),
        pip="a tiny pine needle at its edge"),
    "dune_market": dict(
        name="Dune Market",
        theme="a sunny desert bazaar",
        paper="sand-coloured parchment",
        palette="terracotta, saffron and turquoise with deep brown ink",
        dark="deep brown ink", red="terracotta red",
        border="geometric tile patterns and palm fronds between a thin saffron rule and a thin turquoise rule, like a woven rug fringe",
        corners="geometric tile flourishes, sun medallions and tassels",
        ace=dict(
            spades="the spade is built from woven rug patterns and palm fronds",
            hearts="the heart is a heart of pomegranates and spice sprigs",
            diamonds="the diamond is a mosaic tile diamond with a sun at its centre",
            clubs="the three lobes are three round woven baskets of spices"),
        court=dict(
            j="a bazaar boy with a basket of spices and a patterned cap",
            q="a merchant queen in a veil and a jewelled headdress holding small brass scales",
            k="a caravan king in a turban crown holding a gold-tipped staff"),
        pip="a tiny tile pattern at its edge"),
    "marsh_lanterns": dict(
        name="Marsh Lanterns",
        theme="a foggy marsh lit by floating lanterns",
        paper="mossy pale green-grey parchment",
        palette="moss and bog green, glowing amber and deep teal ink",
        dark="deep teal-black ink", red="deep rose red",
        border="twisted reeds, cattails and hanging moss between a thin moss rule and a thin amber rule, with tiny glowing lanterns",
        corners="lanterns on hooks, reeds, fireflies and lily pads",
        ace=dict(
            spades="the spade is built from cattail leaves with a hanging lantern in its belly",
            hearts="the heart is a glowing heart-shaped lantern with fireflies around it",
            diamonds="the diamond is a lantern glass diamond with a warm flame inside",
            clubs="the three lobes are three lily pads with glowing fireflies"),
        court=dict(
            j="a marsh boy in tall boots with a lantern pole",
            q="a bog queen with a crown of reeds holding a swinging lantern",
            k="a marsh king with a mossy crown and a friendly frog on his shoulder"),
        pip="a tiny firefly glow at its edge"),
    "snowy_hearth": dict(
        name="Snowy Hearth",
        theme="a cosy snowed-in cabin by the fire",
        paper="warm cream-white parchment",
        palette="warm red, cream white and pine green with soft blue shadows",
        dark="deep midnight-blue ink", red="warm hearth red",
        border="a knitted pattern band with holly sprigs and tiny flames between a thin red rule and a thin cream rule",
        corners="holly sprigs, small flames, snowflakes and knitted stars",
        ace=dict(
            spades="the spade is built from snow-dusted fir branches",
            hearts="the heart is a hearth fire of warm flames framed by holly",
            diamonds="the diamond is a knitted argyle diamond with snowflakes",
            clubs="the three lobes are three snowballs topped with holly leaves"),
        court=dict(
            j="a child in a knitted hat holding a warm blanket",
            q="the hearth queen in a red knitted shawl holding a candle",
            k="a winter king with a fur-trimmed crown holding a brass fire poker as a sceptre"),
        pip="a tiny holly leaf at its edge"),
    "harbor_lights": dict(
        name="Harbor Lights",
        theme="a seaside harbour at night",
        paper="sea-foam cream parchment with a faint blue tint",
        palette="navy, sea blue, brass and lantern yellow",
        dark="deep navy ink", red="buoy red",
        border="twisted rope, small anchors and shells between a thin navy rule and a thin brass rule",
        corners="an anchor, a ship's wheel, lighthouse beams and shells",
        ace=dict(
            spades="the spade is formed of a big anchor wrapped in rope",
            hearts="the heart is a red life ring wrapped in rope",
            diamonds="the diamond is a glowing brass lighthouse lens with beams of light",
            clubs="the three lobes are three ship's wheels on a short mast"),
        court=dict(
            j="a dockside boy with a coil of rope and a seagull on his shoulder",
            q="a harbour queen with a shell crown holding a lighthouse lantern",
            k="a sea captain king in a captain's hat crown holding a brass spyglass"),
        pip="a tiny wave curl at its edge"),
    "tavern_feast": dict(
        name="Tavern Feast",
        theme="a warm tavern feast table",
        paper="warm rosy parchment",
        palette="berry red, roasted gold and cream with brown ink",
        dark="dark chocolate-brown ink", red="berry red",
        border="garlands of fruit, small pies, herbs and ribbons between a thin gold rule and a thin red rule",
        corners="fruit bowls, bread baskets and small candles",
        ace=dict(
            spades="the spade is built from leafy herbs with a wooden ladle crossing it",
            hearts="the heart is a heart-shaped pie with a lattice crust and berries",
            diamonds="the diamond is a platter of colourful fruit",
            clubs="the three lobes are three round bread loaves on a wooden board"),
        court=dict(
            j="a kitchen helper with a tray of fresh buns",
            q="the head cook queen in a chef's hat crown holding a wooden spoon as a sceptre",
            k="a feast king with a golden crown holding a big wooden ladle as a sceptre"),
        pip="a tiny sprig of herbs at its edge"),
    "harvest_table": dict(
        name="Harvest Table",
        theme="an autumn harvest table",
        paper="golden straw parchment",
        palette="pumpkin orange, wheat gold, brown and olive green",
        dark="deep brown-olive ink", red="apple red",
        border="wheat ears, autumn leaves and small pumpkins between a thin gold rule and a thin brown rule",
        corners="sheaves of wheat, a pumpkin, apples and sunflowers",
        ace=dict(
            spades="the spade is built from autumn leaves and wheat ears",
            hearts="the heart is a heap of red apples and berries",
            diamonds="the diamond is woven golden wheat with sunflowers",
            clubs="the three lobes are three small pumpkins on a vine"),
        court=dict(
            j="a farm boy in a straw hat holding a wooden rake",
            q="a harvest queen with a crown of wheat holding a basket of apples",
            k="a harvest king with a crown of corn and wheat holding a big sheaf"),
        pip="a tiny wheat ear at its edge"),
    "winter_table": dict(
        name="Winter Welcome Table",
        theme="a welcoming winter holiday table",
        paper="icy cream parchment",
        palette="ice blue, silver, cranberry red and evergreen",
        dark="deep evergreen-navy ink", red="cranberry red",
        border="an evergreen garland with ribbons, small candles and snowflakes between a thin silver rule and a thin blue rule",
        corners="candles, pine boughs, ice crystals and ribbons",
        ace=dict(
            spades="the spade is built from evergreen boughs with small candles",
            hearts="the heart is a wreath of cranberries and holly",
            diamonds="the diamond is a faceted ice crystal gem",
            clubs="the three lobes are three snow-covered pine boughs with a silver bell"),
        court=dict(
            j="a child in mittens carrying a small candle",
            q="the winter hostess holding a silver tray with a steaming teapot",
            k="the winter host king with a crown of icicles and evergreen"),
        pip="a tiny snowflake at its edge"),
}
PILOT = "meadow_picnic"


def block(s):
    return "Set look: %s, %s. Paper %s. Palette: %s. Dark ink is %s and red is %s" % (s["name"], s["theme"], s["paper"], s["palette"], s["dark"], s["red"])


def suit_ink(s, kind):
    return s["dark"] if kind == "dark" else s["red"]


out = {}
for sid, s in SETS.items():
    out[sid + "__frame"] = (
        "the empty face of a playing card, portrait 2:3, the aged %s paper fills the ENTIRE canvas edge to edge with no outer margin, no drop shadow, "
        "no rounded corner cut and nothing beyond the paper. A hand-illustrated ornate border runs all the way round just inside the edge, about 6 percent "
        "thick: %s. Larger illustrated flourishes grow from all four corners, about 16 percent of the width: %s. The flourishes in the top-left and "
        "bottom-right corners are a little smaller and kept tight to the border, so a clear plain paper area is left just inside those two corners for a "
        "rank letter and a small suit. The ENTIRE centre inside the border is plain empty weathered paper with only a few soft stains and fibre texture, "
        "nothing drawn there at all: no pips, no suit symbols, no letters, no numbers, no text. %s." % (s["paper"], s["border"], s["corners"], block(s)))
    for suit, (label, shape, kind) in SUITS.items():
        out["%s__ace_%s" % (sid, suit)] = (
            "one single large ornamental illustration for the centre of the Ace of %s card: a big, bold, instantly recognisable symbol: %s, and %s. "
            "Symmetrical, richly detailed ink linework with watercolour washes, painted in %s, a few small details of the set around it, filling about 80 percent "
            "of the canvas, centred with generous margin. No border, no card, no paper, no text, no letters, no numbers. %s. %s"
            % (label, shape, s["ace"][suit], suit_ink(s, kind), block(s), MAGENTA))
        out["%s__pip_%s" % (sid, suit)] = (
            "one small painted %s pip for number cards: a bold simple perfectly clear symbol: %s with a thick confident dark ink outline and a solid %s fill with soft "
            "watercolour shading, %s. A single isolated symbol centred and filling about 85 percent of the canvas, easy to read when shrunk to 12 pixels, no other "
            "decoration around it, no border, no card, no text, no letters, no numbers. %s. %s"
            % (label, shape, suit_ink(s, kind), s["pip"], block(s), MAGENTA))
    for k, label in COURTS.items():
        out["%s__court_%s" % (sid, k)] = (
            "a storybook %s court figure for the centre of a playing card, a half-length front-facing portrait: %s. Gentle symmetrical pose, bold readable shapes, "
            "friendly face, drawn with ink linework and watercolour, the figure fills about 85 percent of the canvas height and is centred. Only the figure and a "
            "little of their own props, no card, no border, no paper, no suit symbols, no text, no letters, no numbers. %s. %s"
            % (label, s["court"][k], block(s), MAGENTA))

d["card_face_subjects"] = out
d["card_face_held_sets"] = [sid for sid in SETS if sid != PILOT]
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print("card_face_subjects:", len(out), "sets:", len(SETS), "held:", len(d["card_face_held_sets"]))
