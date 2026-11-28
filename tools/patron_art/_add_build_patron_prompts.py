import json, os
p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "prompts.json")
d = json.load(open(p, encoding="utf-8"))
END = ' and nothing else is written anywhere'
def ctp(rar, tier, who, expr, pose, prop, outfit, sil, framing, name):
    return ("the same %s card, same frame and gem, with the character replaced by %s. Expression: %s. Pose: %s. Prop: %s. Outfit colour: %s. "
            "Silhouette: %s. Camera framing: %s. %s The wooden name plate at the bottom reads exactly \"%s\"%s") % (rar, who, expr, pose, prop, outfit, sil, framing, tier, name, END)
UNC = "Uncommon tier: a bit more distinctive, one bright coloured accent, soft light, plain background."
COM = "Common tier: an ordinary tavern folk in a relaxed pose with muted colours and a plain prop, soft even light, small and ordinary silhouette."
FR = "waist-up, the whole character and prop kept inside the frame on the tan parchment background"
TAIL = " Only candles, bowls, furniture and food in the scene"
# id: (rarity, who, expr, pose, prop, outfit, silhouette, name, plain scene)
B = {
 "matchmaker": ("uncommon", "a charming woman with a neat auburn bun and a rose pinned to her vest", "warm", "gently holding two playing cards side by side", "a matched pair of playing cards held up, fully inside the frame", "rose pink and cream", "medium and graceful", "Matchmaker",
   "a friendly avatar in a rose vest setting two matching playing cards side by side on a tavern table."),
 "twin_tally": ("common", "a tidy clerk with short black hair and round spectacles", "content", "writing in a ledger", "a small ledger with two neat tally marks and a quill", "tan and teal", "small and neat", "Twin Tally",
   "a friendly avatar clerk marking two tally strokes in a ledger at a small tavern desk."),
 "double_feature": ("uncommon", "a showman with slicked blond hair and a red bow tie", "excited", "holding up two tickets", "two paper show tickets fanned out, fully inside the frame", "crimson and gold", "medium and lively", "Double Feature",
   "an avatar showman in a red bow tie holding two show tickets beside a small tavern stage with curtains."),
 "trio_tally": ("common", "a cheerful bookkeeper with curly brown hair and an ink-stained apron", "pleased", "counting on three raised fingers", "a short row of three wooden counting beads on a string", "olive green and cream", "small and ordinary", "Trio Tally",
   "a friendly avatar bookkeeper counting three beads on a string at a tavern table."),
 "triple_crown": ("uncommon", "a proud young champion with short wavy hair and a velvet cape", "triumphant", "standing tall", "a small golden crown with three points held high, fully inside the frame", "royal purple and gold", "broad and heroic", "Triple Crown",
   "an avatar champion in a velvet cape holding up a small golden crown beside a tavern trophy shelf."),
 "express_line": ("uncommon", "a brisk train conductor with a neat moustache and a navy cap", "alert", "raising a pocket watch", "a brass pocket watch and a small silver whistle, fully inside the frame", "navy blue and brass", "tall and upright", "Express Line",
   "an avatar conductor in a navy cap holding a pocket watch beside a tiny toy train on a tavern table."),
 "pantry_shelf": ("common", "a kind cook with a grey braid and a flour-dusted apron", "calm", "carrying a jar", "a glass jar of preserves held close to the chest", "warm brown and cream", "small and cosy", "Pantry Shelf",
   "a friendly avatar cook arranging jars of preserves on a wooden pantry shelf."),
 "grand_larder": ("uncommon", "a jolly head cook with rosy cheeks and a tall white hat", "delighted", "proudly presenting", "a big wheel of cheese on a wooden board, fully inside the frame", "golden yellow and cream", "broad and friendly", "Grand Larder",
   "an avatar head cook in a tall white hat showing off a big wheel of cheese in front of a full tavern larder."),
 "second_course": ("common", "a hungry traveller with messy red hair and a green scarf", "happy", "lifting a lid", "a steaming covered dish with the lid lifted, held in both hands", "forest green and tan", "medium and relaxed", "Second Course",
   "a happy avatar traveller lifting the lid off a steaming dish at a tavern table with an empty plate beside it."),
 "banquet_hall": ("uncommon", "a cheerful host with a braided beard and a feast-day tunic", "welcoming", "spreading both arms wide", "a small tray of goblets and a bread loaf, fully inside the frame", "deep red and gold", "broad and warm", "Banquet Hall",
   "an avatar host with arms wide open in front of a long tavern banquet table covered with dishes and candles."),
 "solo_act": ("uncommon", "a confident performer with spiky black hair and a sparkly jacket", "confident", "striking a pose alone", "a single small round-headed microphone stand, fully inside the frame", "teal and silver", "slim and striking", "Solo Act",
   "an avatar performer alone on a small tavern stage under one warm spotlight with a microphone stand."),
 "gold_standard": ("uncommon", "a dignified treasurer with silver hair and a gold-buttoned coat", "proud", "holding up a coin", "a shining gold coin held up beside a small coin jar, fully inside the frame", "deep gold and cream", "medium and dignified", "Gold Standard",
   "an avatar treasurer holding up a shining gold coin beside a jar of coins on a tavern counter."),
}
for pid, (rar, who, expr, pose, prop, outfit, sil, name, plain) in B.items():
    tier = UNC if rar == "uncommon" else COM
    d["ctp_subjects"]["ctp_" + pid] = ctp(rar, tier, who, expr, pose, prop, outfit, sil, FR if rar == "uncommon" else "waist-up", name)
    d["ctp_rarity"][pid] = rar
    d["subjects"][pid] = plain + TAIL
json.dump(d, open(p, "w", encoding="utf-8"), indent=2, ensure_ascii=False)
print("ok")
