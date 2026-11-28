--[[
	SoundIds.lua
	One table of named audio cues and music tracks. Pure data plus tiny helpers, so it runs under plain
	Lua and is unit tested. `Client/Sound.lua` reads it (`playCue`, `setMusicTrack`).

	An empty id ("") means "not picked yet": Sound.lua skips that cue silently. Never invent asset ids;
	pick them from the Roblox audio library and paste them here. `SoundIds.missingCues()` and
	`SoundIds.missingMusic()` list what still needs an id.

	Volumes are per-cue (0 to 1). The player's SFX slider, Mute and the Music slider (Volume panel)
	are applied on top by Sound.lua, so they are not part of this table.
]]

local SoundIds = {}

-- name -> { id = "rbxassetid://<digits>" or "", volume = 0..1, maxLength = seconds? }
SoundIds.Cues = {
	card_deal = { id = "rbxassetid://9114035597", volume = 0.35, maxLength = 0.6 }, -- reuses the deck-flick clip
	card_select = { id = "rbxassetid://9117308777", volume = 0.7, maxLength = 0.35 },
	card_play = { id = "rbxassetid://9113727134", volume = 0.6 },
	shuffle = { id = "rbxassetid://9114035457", volume = 0.5, maxLength = 1.3, fade = 0.2 }, -- ProSoundEffects "Deck Of Cards 5" (3.9 s with chips at the tail): cut to 1.3 s with a 0.2 s fade
	card_flip = { id = "rbxassetid://9117308777", volume = 0.35, maxLength = 0.4 }, -- the deal flip (Client/DealFlip.lua)
	discard = { id = "rbxassetid://9114035597", volume = 0.4 }, -- a Discard was used (Client/FeelHooks.lua)
	chip = { id = "rbxassetid://7381722372", volume = 0.4 },
	chip_big = { id = "rbxassetid://7381723507", volume = 0.5 },
	coin = { id = "rbxassetid://133292918309565", volume = 0.5 },
	buy = { id = "rbxassetid://128537772502751", volume = 0.6 },
	button_click = { id = "rbxassetid://9118728158", volume = 0.35, maxLength = 0.25 },
	hover = { id = "rbxassetid://9118728158", volume = 0.08 },
	boss_intro = { id = "", volume = 0.6 },
	boss_sting = { id = "rbxassetid://81789606015133", volume = 0.55, maxLength = 4 }, -- Floating Noir sting, layered under boss_intro
	night_sting = { id = "rbxassetid://9041792228", volume = 0.5, maxLength = 5 }, -- How The Story Goes, layered into night_clear
	start_door = { id = "rbxassetid://82809472628779", volume = 0.5, maxLength = 2.5 }, -- Door2DecayOpen, the run start door
	boss_defeat = { id = "", volume = 0.6 },
	win = { id = "rbxassetid://1170853519", volume = 0.5 },
	lose = { id = "rbxassetid://7381722902", volume = 0.5 },
	map_open = { id = "", volume = 0.4 },
	road_choose = { id = "", volume = 0.5 },
	compass_turn = { id = "", volume = 0.3 },
	shop_enter = { id = "rbxassetid://9118835414", volume = 0.4 }, -- Peddler greets you (Client/ShopScene.lua)
	shop_buy = { id = "rbxassetid://128537772502751", volume = 0.5 },
	shop_reroll = { id = "rbxassetid://9114035457", volume = 0.4 },
	shop_cant = { id = "rbxassetid://9118728158", volume = 0.25 },
	page_turn = { id = "rbxassetid://9118835414", volume = 0.5, maxLength = 1.0, startAt = 0.8, fade = 0.25 }, -- Tavern Ledger page or tab change (ProSoundEffects "Scrapbook Open And Turn Pages 2")
	scroll_open = { id = "rbxassetid://9118835650", volume = 0.45, maxLength = 1.9 }, -- any scroll or panel popup opens (Client/PopupShield.lua; ProSoundEffects "Scrapbook Open And Turn Pages 6")
	scroll_close = { id = "rbxassetid://9118838541", volume = 0.35, maxLength = 0.7 }, -- it closes (ProSoundEffects "Scraping Brisk Plastic Wood 1")
	-- Backlog 6 named cues with no id yet (chat Claude fills them from the Roblox audio library; an empty id plays nothing)
	score_tick = { id = "rbxassetid://7381722372", volume = 0.35, maxLength = 0.3 }, -- each card or chip beat while a hand scores
	score_total = { id = "rbxassetid://7381723507", volume = 0.6 }, -- the final total lands
	patron_trigger = { id = "rbxassetid://133292918309565", volume = 0.4, maxLength = 0.6 }, -- a Patron's effect fires (Client/PatronRow.trigger)
	round_clear = { id = "rbxassetid://1170853519", volume = 0.55 }, -- Round Complete plate (Client/RoundRewardBanner)
	defeat = { id = "rbxassetid://7381722902", volume = 0.5 }, -- the run is lost (Run Over screen)
	-- table and shop feel pass: three more moments, all on ids already used above (no new asset id)
	card_deselect = { id = "rbxassetid://9117308777", volume = 0.4, maxLength = 0.3 }, -- a selected hand card is put back (Client/init.client.lua)
	shop_sell = { id = "rbxassetid://133292918309565", volume = 0.5, maxLength = 0.6 }, -- a Patron is sold (Client/Shop.lua)
	pack_open = { id = "rbxassetid://9118835650", volume = 0.45, maxLength = 1.2 }, -- a pack opens and its cards are laid out (Client/PackRevealFX.lua)
	-- sound pass: two moments that only clicked before. No id of their own; Engine/SoundFX.Layers builds them from the ids above.
	reward_claim = { id = "", volume = 0.5 }, -- a Season, Collection, login or daily reward is claimed
	night_clear = { id = "", volume = 0.5 }, -- the Night Cleared plate opens (Client/NightVictory.lua)
}

-- Quiet looping beds (not cues: Engine/Ambience sets the volume, 0.12 and 0.06 while scoring). Empty id = silent until picked.
SoundIds.Ambience = { tavern = { id = "rbxassetid://80194136724318", volume = 0.12 } } -- "Medieval Folk Tavern Ambient Melody" (187 s), see claude/AUDIO-CREDITS.md

-- Optional alternates for the coin cascade (not the default, so nothing regresses): try them in Studio with DebugGoto "sfx:<cue>".
SoundIds.CoinAlternates = { "rbxassetid://9113849583", "rbxassetid://9121189379" } -- "Coin Throws 2" (2.4 s), "BagOfCoins"

-- Display/iteration order (pairs order is not stable).
SoundIds.CueOrder = {
	"card_deal", "card_select", "card_play", "shuffle", "card_flip", "discard", "chip", "chip_big", "coin", "buy", "button_click",
	"hover", "boss_intro", "boss_sting", "night_sting", "start_door", "boss_defeat", "win", "lose", "map_open", "road_choose", "compass_turn",
	"shop_enter", "shop_buy", "shop_reroll", "shop_cant", "page_turn", "scroll_open", "scroll_close",
	"score_tick", "score_total", "patron_trigger", "round_clear", "defeat",
	"card_deselect", "shop_sell", "pack_open", "reward_claim", "night_clear", "jingle_run", "jingle_boss", "jingle_round",
}

-- the eleven cue names the backlog asked for; every one must exist in Cues (an empty id is a safe no-op)
SoundIds.Named = { "card_deal", "card_select", "card_play", "score_tick", "score_total", "patron_trigger", "coin", "round_clear", "defeat", "button_click", "shop_buy" }

-- Music tracks by key. `region_<id>` plays on the gameplay table while the Night's stop is in that region
-- (empty = fall back to the plain gameplay track).
SoundIds.Music = {
	menu = "rbxassetid://98036668678766", -- Lantern Waltz, the default for the menu and the table (the old menu and table beds are kept in claude/AUDIO-CREDITS.md)
	gameplay = "rbxassetid://98036668678766",
	shop = "rbxassetid://86731472483471",
	boss = "rbxassetid://1836104000", -- Boss Theme (Determined Epic Theme, 67 s)
	boss_b = "rbxassetid://1846428560", -- Forces Of Nature B (122 s), alternates with the Boss Theme
	-- the tavern rotation (Engine/MusicRotation): menu, table and map shuffle through these
	lantern_waltz = "rbxassetid://98036668678766",
	midnight_fiddle = "rbxassetid://117317104791371",
	harvest_jig = "rbxassetid://98712372839588",
	dragons_breath_inn = "rbxassetid://126739564081315",
	dragon_hearth = "rbxassetid://111233827644639",
	through_the_trees = "rbxassetid://88648897274533",
	would_have_followed = "rbxassetid://119001521651646",
	folk_tavern = "rbxassetid://80194136724318", -- Medieval Folk Tavern Ambient Melody (187 s)
	map = "rbxassetid://88648897274533", -- Through the Trees: Round Select and the Tavern Map have their own theme, never the shop or table song
	runover = "rbxassetid://119001521651646", -- I Would Have Followed: the Run Over and Victory screens
	victory_fanfare = "rbxassetid://1845466596", -- listed in Music tracks so it can be heard; the jingle cue plays it once at the right moment
	region_road = "",
	region_meadow = "",
	region_river = "",
	region_peaks = "",
	region_desert = "",
	region_swamp = "",
	region_snow = "",
	region_coast = "",
	region_tavern = "",
}

-- One-shot victory jingles (played through Cues jingle_run, jingle_boss, jingle_round; Engine/MusicRotation.JINGLES says which moment)
SoundIds.Cues.jingle_run = { id = "rbxassetid://1845466596", volume = 0.6, maxLength = 20 } -- Triumphant Fanfare: Run complete and the Victory screen
SoundIds.Cues.jingle_boss = { id = "rbxassetid://1835323453", volume = 0.55, maxLength = 31 } -- March of Justice: a cleared Boss Round
SoundIds.Cues.jingle_round = { id = "rbxassetid://83315768373322", volume = 0.5, maxLength = 14 } -- Conquering Heroes Link: a cleared normal round

SoundIds.MusicOrder = {
	"menu", "gameplay", "shop", "map", "runover", "boss", "boss_b", "lantern_waltz", "midnight_fiddle", "harvest_jig", "dragons_breath_inn", "dragon_hearth",
	"through_the_trees", "would_have_followed", "folk_tavern", "victory_fanfare", "region_road", "region_meadow", "region_river", "region_peaks",
	"region_desert", "region_swamp", "region_snow", "region_coast", "region_tavern",
}

-- Gameplay-table music keys: the plain gameplay track and one per biome. Changing between them crossfades.
function SoundIds.isTableKey(key)
	return key == "gameplay" or (type(key) == "string" and string.sub(key, 1, 7) == "region_")
end

-- Crossfade (fade out, swap, fade in) only between two gameplay-table tracks, never for menu, shop or boss music.
function SoundIds.shouldCrossfade(fromKey, toKey)
	return fromKey ~= nil and fromKey ~= toKey and SoundIds.isTableKey(fromKey) and SoundIds.isTableKey(toKey)
end

function SoundIds.isValidId(id)
	return type(id) == "string" and string.match(id, "^rbxassetid://%d+$") ~= nil and id ~= "rbxassetid://0"
end

-- The id for a cue, or nil when the cue is unknown or has no id yet.
function SoundIds.cueId(name)
	local cue = SoundIds.Cues[name]
	if cue and SoundIds.isValidId(cue.id) then
		return cue.id
	end
	return nil
end

-- Per Card Set sound identity. SetCues[setId][cueName] = { id =, volume =, maxLength = } overrides that cue for one set (any field
-- left out comes from the classic cue). No set has an override yet: never invent ids, paste them from the Roblox audio library.
-- Only the UI cues below may be varied, so a set can never silence a game sound.
SoundIds.SetCues = {}
SoundIds.SetCueNames = { "button_click", "scroll_open", "scroll_close" } -- single id cues only; layered cues (reward_claim, night_clear) are built from these in Engine/SoundFX

-- The cue table to play for `name` while `setId` is equipped: the set's own variant when it has a valid id, otherwise the classic cue.
function SoundIds.cueFor(name, setId)
	local base = SoundIds.Cues[name]
	local set = setId and SoundIds.SetCues[setId]
	local variant = set and set[name]
	if base and variant and SoundIds.isValidId(variant.id) then
		return {
			id = variant.id,
			volume = variant.volume or base.volume,
			maxLength = variant.maxLength or base.maxLength,
			startAt = variant.startAt or base.startAt,
			fade = variant.fade or base.fade,
		}
	end
	return base
end

-- Music key for a gameplay table in `regionId`; falls back to "gameplay" when that region has no track.
function SoundIds.regionMusicKey(regionId)
	local key = "region_" .. tostring(regionId)
	if SoundIds.isValidId(SoundIds.Music[key]) then
		return key
	end
	return "gameplay"
end

function SoundIds.missingCues()
	local out = {}
	for _, name in ipairs(SoundIds.CueOrder) do
		if not SoundIds.cueId(name) then
			table.insert(out, name)
		end
	end
	return out
end

-- Cues that still make no sound at all: no id of their own and no composite layers (Engine/SoundFX.Layers). Only boss_intro stays silent.
function SoundIds.silentCues()
	local ok, SoundFX = pcall(function() return require(script.Parent.SoundFX) end)
	local out = {}
	for _, name in ipairs(SoundIds.CueOrder) do
		local layered = ok and SoundFX.layersFor(name) ~= nil
		if not SoundIds.cueId(name) and not layered then
			table.insert(out, name)
		end
	end
	return out
end

function SoundIds.missingMusic()
	local out = {}
	for _, key in ipairs(SoundIds.MusicOrder) do
		if not SoundIds.isValidId(SoundIds.Music[key]) then
			table.insert(out, key)
		end
	end
	return out
end

return SoundIds
