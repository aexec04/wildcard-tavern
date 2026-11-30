--[[
	Shared/Engine/RunOverSkins.lua
	The per Card Set look of the Run Over screen (Client/RunOverSkin.lua draws it, Client/GameOver.lua lays it out). Data only plus a few pure
	helpers, so a test can build and check every set without a screen.

	RunOverSkins.SETS[setId]    the pieces of one set: palette (rgb triples), frame, banner, ribbon, crest, button plate keys, icon art
	RunOverSkins.get(setId)     the skin with every art id resolved from the art maps, or nil: classic_tavern, an unknown set and a set whose
	                            required art (frame, banner) is missing keep the existing look (the classic fallback)
	RunOverSkins.ICONS          fact icon names and where their art comes from (the set's own HUD icons, then shared painted icons)
	RunOverSkins.contrast(a, b) WCAG contrast ratio of two rgb triples
	RunOverSkins.OUTER          pixels the frame adds around the panel (the layout reserves them so the frame never leaves the screen)
	RunOverSkins.ICON_GUTTER    pixels at the left of every fact row for its icon

	Every piece is existing painted art of that set (SetSkinArt panel frame, HudKitArt banner and icons, PaintedKitArt plates); the dark plates,
	the gold pills and the ribbons are drawn in code from the palette so text always stands on a dark fill (4.5 to 1 or better).
]]

local RunOverSkins = {}

RunOverSkins.OUTER = 40
RunOverSkins.ICON_GUTTER = 32
RunOverSkins.ICON_SIZE = 22
RunOverSkins.MAX_ASPECT = 5.0 -- the set plates are whole pictures: a button wider than 5 to 1 would fall back to the classic ornate plate

-- palette keys: panel (behind everything), plate (facts), inset (Patrons and boons), trim (outline), gold (headings and values), text (body),
-- ribbon (heading ribbon fill), pill (unlock pill fill), pillText
local function pal(panel, plate, inset, trim, gold, ribbon, pill)
	return { panel = panel, plate = plate, inset = inset, trim = trim, gold = gold, text = { 250, 246, 236 }, ribbon = ribbon, pill = pill, pillText = { 255, 246, 220 } }
end

-- a set's palette from its ThemeScenes wash colour (every plate stays dark so cream words reach 4.5 to 1 and more; the test measures it)
local function scale(c, f) return { math.floor(c[1] * f + 0.5), math.floor(c[2] * f + 0.5), math.floor(c[3] * f + 0.5) } end
local function derive(tint)
	local lift = { math.floor(tint[1] + (255 - tint[1]) * 0.55), math.floor(tint[2] + (255 - tint[2]) * 0.55), math.floor(tint[3] + (255 - tint[3]) * 0.55) }
	return pal(scale(tint, 0.14), scale(tint, 0.22), scale(tint, 0.17), lift, { 255, 214, 130 }, scale(tint, 0.36), { 130, 88, 30 })
end

-- frame = SetSkinArt <set>_panel_frame, banner = HudKitArt <set>__banner (tinted), both UPLOADED image sizes (Roblox keeps at most 1023 px: the
-- 1536 x 1024 frames are 1023 x 682, read with AssetService:CreateEditableImageAsync). frame l, r, t, b = the border of the art in those pixels
-- (measured from the alpha of the source PNG, the centre is transparent so stretching it shows nothing). cap = the painted end of the banner.
local function set(tint, frame, banner)
	return { tint = tint, palette = derive(tint), frame = frame, banner = banner, hud = true }
end
local function fr(l, r, t, b) return { art = "SetSkinArt", w = 1023, h = 682, l = l, r = r, t = t, b = b } end
local function bn(w, h) return { art = "HudKitArt", w = w, h = h, cap = math.floor(w * 0.2 + 0.5), tint = nil } end

RunOverSkins.SETS = {
	winter_evening = {
		palette = pal({ 12, 18, 36 }, { 20, 30, 56 }, { 14, 22, 44 }, { 120, 185, 245 }, { 255, 214, 130 }, { 34, 56, 104 }, { 150, 104, 36 }),
		frame = { art = "SetSkinArt", w = 1023, h = 682, l = 160, r = 160, t = 113, b = 113 },
		banner = { art = "HudKitArt", w = 1023, h = 293, cap = 203, tint = { 70, 96, 160 } },
		tint = { 60, 110, 190 }, hud = true,
	},
}
local ROLL = {
	{ "festival_night", { 255, 170, 80 }, fr(228, 263, 129, 149), bn(983, 386) },
	{ "closing_time", { 170, 80, 40 }, fr(137, 143, 63, 83), bn(970, 324) },
	{ "golden_gala", { 230, 180, 60 }, fr(119, 119, 117, 91), bn(981, 370) },
	{ "meadow_picnic", { 90, 170, 80 }, fr(218, 195, 101, 157), bn(1023, 315) },
	{ "riverside_evening", { 70, 100, 170 }, fr(154, 140, 80, 183), bn(1001, 309) },
	{ "summit_camp", { 110, 140, 190 }, fr(165, 179, 124, 109), bn(996, 487) },
	{ "dune_market", { 220, 160, 80 }, fr(188, 230, 119, 132), bn(943, 324) },
	{ "marsh_lanterns", { 60, 130, 100 }, fr(158, 183, 112, 119), bn(976, 357) },
	{ "snowy_hearth", { 120, 160, 210 }, fr(174, 175, 113, 117), bn(966, 444) },
	{ "harbor_lights", { 50, 110, 160 }, fr(213, 212, 60, 60), bn(1004, 353) },
	{ "tavern_feast", { 200, 120, 50 }, fr(129, 129, 125, 142), bn(978, 356) },
	{ "harvest_table", { 190, 120, 40 }, fr(159, 161, 126, 149), bn(994, 426) },
}
for _, row in ipairs(ROLL) do
	local def = set(row[2], row[3], row[4])
	def.banner.tint = scale(row[2], 0.8)
	RunOverSkins.SETS[row[1]] = def
end

-- the fact and button icons: kind -> { set = HudKit suffix (the set's own painted icon) or nil, art, key (shared painted art when the set has none) }
RunOverSkins.ICONS = {
	star = { art = "PaintedKitArt", key = "pk_w_icon_crown" },
	trophy = { set = "icon_target", art = "PaintedKitArt", key = "pk_w_icon_crown" },
	coins = { set = "icon_tips", art = "MenuIconArt", key = "menu_coinjar" },
	book = { art = "MenuIconArt", key = "how_to_play" },
	road = { art = "MenuIconArt", key = "road_ahead" },
	dice = { art = "MenuIconArt", key = "menu_dicecup" },
	cards = { set = "icon_hands", art = "PaintedKitArt", key = "pk_w_icon_spade" },
	bulb = { art = "PaintedKitArt", key = "pk_w_icon_bulb" },
	share = { art = "MenuIconArt", key = "news" },
	challenge = { art = "MenuIconArt", key = "boss_rush" },
	badge = { art = "PaintedKitArt", key = "pk_w_icon_crown" },
	wincard = { art = "PaintedKitArt", key = "pk_w_icon_spade" },
	invite = { art = "MenuIconArt", key = "invite" },
}

-- icon kind -> name of the painted icon piece when it differs from the kind
RunOverSkins.PAINTED_ICON = { challenge = "swords", badge = "medal", wincard = "card" }

-- fact row -> icon kind (GameOver tags each line with one of these names)
RunOverSkins.FACT_ICON = { best = "star", score = "trophy", tips = "coins", record = "book", road = "road", unlock = "dice", deck = "cards", tip = "bulb" }
-- Run Over button name -> icon kind
RunOverSkins.BUTTON_ICON = { ShareResult = "share", ChallengeFriend = "challenge", SaveBadge = "badge", WinCard = "wincard", InviteFriends = "invite" }

local function load(name)
	local ok, m = pcall(function() return require(script.Parent[name]) end)
	return ok and type(m) == "table" and m or nil
end

local function id(art, key)
	local map = art and load(art)
	local v = map and map[key]
	if type(v) == "string" and v ~= "" and v ~= "rbxassetid://0" then return v end
	return nil
end
RunOverSkins.artId = id

function RunOverSkins.get(setId)
	local def = setId and RunOverSkins.SETS[setId]
	if not def then return nil end
	local frameId, bannerId = id(def.frame.art, setId .. "_panel_frame"), id(def.banner.art, setId .. "__banner")
	if not (frameId and bannerId) then return nil end -- required art missing: the classic look
	local skin = { id = setId, palette = def.palette, frame = { image = frameId, w = def.frame.w, h = def.frame.h, l = def.frame.l, r = def.frame.r, t = def.frame.t, b = def.frame.b },
		banner = { image = bannerId, w = def.banner.w, h = def.banner.h, cap = def.banner.cap, tint = def.banner.tint },
		crest = id("RunOverSkinArt", setId .. "__crest") or ((def.tint and def.tint[3] > def.tint[1]) and id("AmbientArt", "ambient_snowflake") or nil), icons = {} } -- the set's own painted crest first, else the snowflake on the cold sets
	for kind, src in pairs(RunOverSkins.ICONS) do
		-- painted gold icon of this set (RunOverSkinArt <set>__icon_<name>) first, then the set's HUD icon, then the shared art
		local pick = id("RunOverSkinArt", setId .. "__icon_" .. (RunOverSkins.PAINTED_ICON[kind] or kind))
			or (src.set and def.hud and id("HudKitArt", setId .. "__" .. src.set)) or id(src.art, src.key)
		if pick then skin.icons[kind] = pick end
	end
	return skin
end

-- WCAG relative luminance and contrast of 0..255 rgb triples
local function lin(c)
	c = c / 255
	return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
end
local function lum(c) return 0.2126 * lin(c[1]) + 0.7152 * lin(c[2]) + 0.0722 * lin(c[3]) end
function RunOverSkins.contrast(a, b)
	local la, lb = lum(a), lum(b)
	if la < lb then la, lb = lb, la end
	return (la + 0.05) / (lb + 0.05)
end

-- the set ids that have a skin and every id ThemeScenes lists (the test walks both)
function RunOverSkins.ids()
	local out = {}
	for k in pairs(RunOverSkins.SETS) do out[#out + 1] = k end
	table.sort(out)
	return out
end

return RunOverSkins
