--[[
	Shared/Engine/AdminJumpKeys.lua
	One table of every jump the Studio-only admin panel (Client/AdminJumpPanel) shows as a button. Add a key here and a button
	appears. Each value is a DebugGoto value: it must parse through DebugGotoRules (tested), so a key that does not exist yet
	cannot be listed. shouldBuild(isStudio) is the guard the panel uses: it never builds outside Studio.
]]

local AdminJumpKeys = {}

AdminJumpKeys.ROW_HEIGHT = 44 -- touch size
AdminJumpKeys.REPEAT_GAP = 0.3 -- seconds between clearing the attribute and setting it again, so the same key can run twice
AdminJumpKeys.RUN_WAIT = 12 -- seconds to wait for a started run before the key is sent anyway

-- window size presets of the panel's size row: each one is the existing scale:<w>x<h> key
AdminJumpKeys.SIZE_PRESETS = { { w = 800, h = 360 }, { w = 1280, h = 720 }, { w = 1920, h = 1080 }, { w = 2560, h = 1440 }, { w = 3840, h = 2160 } }
AdminJumpKeys.MAX_RECENT = 8
AdminJumpKeys.SMALL_ROW = 32 -- chips and tabs (the main buttons keep ROW_HEIGHT)
AdminJumpKeys.TEXT_SIZE = 14

-- dark plate palette, 0 to 255 RGB. PAIRS lists every text on plate pairing the panel draws; a test checks each is at least 4.5:1.
AdminJumpKeys.PALETTE = {
	plate = { 22, 25, 31 }, row = { 44, 50, 62 }, rowOn = { 70, 84, 112 }, text = { 236, 239, 246 },
	dim = { 170, 178, 192 }, accent = { 245, 205, 115 }, accentOn = { 30, 24, 10 }, accentFill = { 245, 205, 115 },
}
AdminJumpKeys.PAIRS = { { "text", "plate" }, { "text", "row" }, { "text", "rowOn" }, { "dim", "plate" }, { "dim", "row" },
	{ "accent", "plate" }, { "accent", "row" }, { "accentOn", "accentFill" } }
function AdminJumpKeys.contrast(a, b)
	local function lum(c)
		local t = {}
		for i = 1, 3 do
			local v = c[i] / 255
			t[i] = v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
		end
		return 0.2126 * t[1] + 0.7152 * t[2] + 0.0722 * t[3]
	end
	local la, lb = lum(a), lum(b)
	if la < lb then la, lb = lb, la end
	return (la + 0.05) / (lb + 0.05)
end

-- the panel's groups, in tab order. Every key belongs to exactly one (groupOf).
AdminJumpKeys.GROUPS = { "Screens", "Rounds and Nights", "Bosses", "Shop", "Cards and Sets", "Scale and Window sizes", "Cheats", "Debug" }

function AdminJumpKeys.groupOf(value)
	local v = tostring(value)
	local function has(...) for _, p in ipairs({ ... }) do if v == p or v:sub(1, #p) == p then return true end end return false end
	if has("scale:") then return "Scale and Window sizes" end
	if has("tips:", "patrons:", "sellpatron", "endrun", "freshsave") then return "Cheats" end
	if has("sweep", "audit:", "selfcheck", "tablecheck", "decorcheck", "screencheck", "perf", "sfx:", "beatslow:", "loading", "spectate", "seed") then return "Debug" end
	if v:match("^boss%d*:") or v == "boss1" then return "Bosses" end
	if has("shop", "store", "haggle", "packroom", "reward", "rarity") then return "Shop" end
	if has("menu:", "tome:cardsets", "collection", "recipes:", "tag:", "wildcard", "legendary", "drawer:") then return "Cards and Sets" end
	if has("round", "night:", "boon", "victory", "gameover", "road", "playhand", "runover") then return "Rounds and Nights" end
	return "Screens" -- menu, news, map, settings, share, daily, weekly, season, tome pages, Tavern Map nights
end

-- { { name, entries = { row ... } } ... } for every group (button rows only, in list order)
function AdminJumpKeys.grouped(ids)
	local byName, out = {}, {}
	for _, g in ipairs(AdminJumpKeys.GROUPS) do
		byName[g] = { name = g, entries = {} }
		out[#out + 1] = byName[g]
	end
	for _, e in ipairs(AdminJumpKeys.list(ids)) do
		if not e.heading then
			local g = byName[AdminJumpKeys.groupOf(e.value)]
			g.entries[#g.entries + 1] = e
		end
	end
	return out
end

-- rows whose label or key contains every word of query (case blind). An empty query returns all rows.
function AdminJumpKeys.search(entries, query)
	local words = {}
	for w in tostring(query or ""):lower():gmatch("%S+") do words[#words + 1] = w end
	if #words == 0 then return entries end
	local out = {}
	for _, e in ipairs(entries) do
		if not e.heading then
			local hay = (tostring(e.label) .. " " .. tostring(e.value)):lower()
			local ok = true
			for _, w in ipairs(words) do
				if not hay:find(w, 1, true) then ok = false break end
			end
			if ok then out[#out + 1] = e end
		end
	end
	return out
end

-- newest first, unique, at most MAX_RECENT. Returns the same table.
function AdminJumpKeys.pushRecent(recent, key)
	for i = #recent, 1, -1 do
		if recent[i] == key then table.remove(recent, i) end
	end
	table.insert(recent, 1, key)
	while #recent > AdminJumpKeys.MAX_RECENT do table.remove(recent) end
	return recent
end

-- pin or unpin a key in the favorites list (kept in pin order). Returns true when it is now pinned.
function AdminJumpKeys.toggleFavorite(favs, key)
	for i, k in ipairs(favs) do
		if k == key then table.remove(favs, i) return false end
	end
	favs[#favs + 1] = key
	return true
end

-- the "where am I" header: { line1, line2 } from the live client state (any field may be missing)
function AdminJumpKeys.headerLines(state)
	if type(state) ~= "table" or state.night == nil then return "No run yet", "Press a key to start one" end
	local function show(v) if v == nil then return "-" end return tostring(v) end
	local l1 = string.upper(show(state.phase)) .. "   Night " .. show(state.night) .. "   Round " .. show(state.round)
	local l2 = "Tips " .. show(state.tips) .. "   Seed " .. show(state.seed or state.runSeed)
	return l1, l2
end

-- true only in Studio (the caller passes RunService:IsStudio())
function AdminJumpKeys.shouldBuild(isStudio)
	return isStudio == true
end

-- keys that work without a live run
AdminJumpKeys.NO_RUN = { menu = true, round1 = true, store = true, map = true, news = true, season = true, collection = true,
	["tome:cardsets"] = true, ["tome:badges"] = true, ["tome:legend"] = true, ["tome:flair"] = true, ["tome:stats"] = true,
	loading = true, perf = true, ["map:night=1"] = true, ["map:night=4"] = true, ["map:night=8"] = true,
	["scale:800x450"] = true, ["scale:1024x768"] = true, ["scale:off"] = true, ["sfx:ladder"] = true,
	["scale:800x360"] = true, ["scale:1280x720"] = true, ["scale:1920x1080"] = true, ["scale:2560x1440"] = true, ["scale:3840x2160"] = true }

-- Rows for the panel, most used first. ids (real registry ids, passed by the panel):
--   bosses = { { id, name } ... } (BossRounds.Definitions), recipes = { id ... }, tags = { id ... }
-- Each row is { label, value, needsRun } for a button, or { label, heading = true } for a 24 px group heading (not a button).
AdminJumpKeys.HEADING_HEIGHT = 24
function AdminJumpKeys.list(ids)
	ids = ids or {}
	local bosses = ids.bosses or {}
	local recipes = ids.recipes or {}
	local tags = ids.tags or {}
	local sets = ids.sets or {} -- { { id, name } ... } from CosmeticSets.Definitions
	local out, seen = {}, {}
	local function add(label, value)
		if seen[value] then return end -- a key is listed once, the first time
		seen[value] = true
		out[#out + 1] = { label = label, value = value, needsRun = not AdminJumpKeys.NO_RUN[value] }
	end
	local function heading(label) out[#out + 1] = { label = label, heading = true } end
	-- the keys used most
	add("Start run", "round1")
	add("Night 2", "night:2")
	add("Boon", "boon")
	add("Reward", "reward")
	add("Victory", "victory")
	if recipes[1] then add("Recipes", "recipes:" .. recipes[1]) end
	if bosses[1] then add("Boss", "boss2:" .. bosses[1].id) end
	heading("Screens")
	add("Menu", "menu")
	add("Store", "store")
	add("Map", "map")
	add("Boss table", "boss1")
	heading("Nights")
	for n = 1, 12 do add("Night " .. n, "night:" .. n) end
	heading("Run")
	add("Sell a Patron", "sellpatron")
	add("Counter, 20 Tips", "shop:20")
	add("End run", "endrun")
	add("End run, win", "endrun:win")
	heading("Recipes")
	for i = 1, math.min(3, #recipes) do add("Recipe " .. i, "recipes:" .. recipes[i]) end
	heading("Patrons")
	add("One Patron", "patrons:1")
	add("Full table (5)", "patrons:5")
	if #tags > 0 then
		heading("Tags")
		for _, id in ipairs(tags) do add("Tag " .. id:gsub("_", " "), "tag:" .. id) end
	end
	if #bosses > 0 then
		heading("Bosses")
		for _, b in ipairs(bosses) do add(b.name or b.id, "boss3:" .. b.id) end
	end
	heading("Menu screens")
	add("News", "news")
	add("Collection", "collection")
	add("Card Sets page", "tome:cardsets")
	add("Loading screen", "loading")
	add("Tavern Map, Night 1", "map:night=1")
	add("Tavern Map, Night 4", "map:night=4")
	add("Tavern Map, Night 8", "map:night=8")
	add("Draft by rarity", "rarity")
	add("Settings", "settings")
	add("Share and Invite", "share")
	heading("Daily and meta")
	add("Daily Rewards", "daily")
	add("Daily board, done", "daily:done")
	add("Weekly board", "weekly")
	add("Fixed seed run", "seed")
	add("Fresh profile", "freshsave")
	add("Spectate (needs 2nd player)", "spectate")
	add("Season track", "season")
	add("Badges", "tome:badges")
	add("Legends", "tome:legend")
	add("Flair", "tome:flair")
	add("Stats", "tome:stats")
	add("Performance", "perf")
	add("Phone size", "scale:800x450")
	add("Tablet size", "scale:1024x768")
	add("Full size", "scale:off")
	add("Sound ladder", "sfx:ladder")
	if #sets > 0 then
		heading("Card Sets")
		for _, s in ipairs(sets) do add(s.name or s.id, "menu:" .. s.id) end
	end
	heading("Checks")
	add("Visit every screen", "sweep")
	add("Stop the visit", "sweep:stop")
	add("Audit v2", "audit:v2")
	add("Self check", "selfcheck")
	add("Table check", "tablecheck")
	add("Decor check", "decorcheck")
	add("Screen check", "screencheck")
	heading("Window sizes")
	for _, sz in ipairs(AdminJumpKeys.SIZE_PRESETS) do add(sz.w .. "x" .. sz.h, "scale:" .. sz.w .. "x" .. sz.h) end
	heading("Cheats")
	add("Give 50 Tips", "tips:50")
	add("Give 200 Tips", "tips:200")
	add("Give 1000 Tips", "tips:1000")
	heading("Run screens")
	add("Haggle", "haggle")
	add("Haggle, good", "haggle:good")
	add("Haggle, bad", "haggle:bad")
	add("Choose a road", "road")
	add("Round select", "roundselect")
	add("Round win", "roundwin")
	add("Game over", "gameover")
	add("Patron drawer open", "drawer:open")
	add("Patron drawer closed", "drawer:closed")
	add("Run Over", "runover")
	add("Run Over, win", "runover:win")
	add("Pack, make room", "packroom")
	add("Wildcard effect", "wildcard")
	add("Legendary effect", "legendary")
	add("Play a hand", "playhand")
	add("Play, keep round", "playhand:keep")
	add("Slow beats on", "beatslow:on")
	add("Freeze a beat", "beatslow:freeze")
	add("Slow beats off", "beatslow:off")
	add("Round win sounds", "sfx:roundwin")
	add("Counter screen", "shop")
	add("Round won", "roundwin")
	add("Game over", "gameover")
	return out
end

return AdminJumpKeys
