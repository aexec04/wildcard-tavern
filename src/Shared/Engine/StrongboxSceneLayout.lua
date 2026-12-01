--[[
	Shared/Engine/StrongboxSceneLayout.lua
	Pure geometry for the painted rooms behind The Strongbox pages (art category `strongbox_scenes`, 1536x1024 each; drawn by
	Client/StrongboxRoom, used by Rewards, Daily, Quests and Season). One room per page, shown FULL BLEED: the picture fills the whole window with
	ScaleType Crop (cropped, never stretched, never a black band at any aspect ratio), and each page's panel sits ON the room's main prop.

	M.TABS[tab]  { key, content = { x0, y0, x1, y1 } (fractions of the PICTURE: the prop the page sits on), min = { w, h }, max = { w, h } or nil,
	               natural = true when the page keeps its own size and is only centred on the prop (Season) }
	M.crop(W, H)               -> { x, y, w, h }  where the whole picture lands in a W x H window under Crop (parts outside are clipped)
	M.map(frac, W, H)          -> { x, y, w, h }  a picture fraction rect mapped THROUGH that Crop transform (window pixels, may stick out)
	M.safe(W, H)               -> the window area a page may use: below the tab strip, 8 px clear at the sides and bottom
	M.place(tab, W, H, want)   -> { tab, key, image, mapped, mode = "prop" | "fill", rect }
	  prop: rect is the prop's rect clipped to the safe area (capped to `max`, centred; for a natural page the page's own size `want` centred on the
	        prop and kept inside the safe area). Only when the clipped prop is at least `min` wide and tall (a phone crop that cuts the prop away gives fill).
	  fill: the room still shows full bleed behind the page, but the page keeps its own plain plate and size (the current look).

	The prop fractions are the ones the prompts in tools/patron_art/_add_strongbox_scene_prompts.py ask for; if a regenerated picture puts a prop
	somewhere else, change them here (one place) and the tests keep checking every window size.
]]

local PanelLayout = require(script.Parent.PanelLayout)

local M = {}

M.ASPECT = 1536 / 1024
M.SCRIM = 0.6 -- BackgroundTransparency of a page's dark plate over its prop (the plate keeps 15 px words readable on the painted wood)
M.FILL_DIM = 0.5 -- BackgroundTransparency of the black dim over the room when the page keeps its plain plate (fill mode)

function M.scrim(tab) -- the plate's BackgroundTransparency over its prop: a page's own `scrim`, else SCRIM
	local def = M.TABS[tab]
	return def and def.scrim or M.SCRIM
end
M.SIDE = 8
M.BOTTOM = 8

-- tab ids -> the page ids the panels register with OverlayManager
M.PAGE_IDS = { rewards = "collectionRewards", daily = "dailyRewards", quests = "quests", season = "season" }

M.TABS = {
	-- the vault: the tall shelving unit in the middle (rewards scroll in rows on its shelf boards)
	rewards = { key = "strongbox_rewards", content = { 0.20, 0.15, 0.80, 0.90 }, min = { 340, 260 }, max = { 1000, 900 } },
	-- the bar calendar wall: the wide day board with seven slots
	-- measured on the painted picture (1536x1024): the brass-trimmed board spans x 360..1176, y 280..680 (the prompt asked for 0.12..0.88 / 0.28..0.76, the
	-- art came out narrower and shorter, so the panel hung off the board and read as a second picture)
	-- The Daily page has no panel any more: its tags hang from the board's hooks (Engine/DailyBoardLayout holds the measured hook and slot positions),
	-- so its container is fully transparent (scrim 1) and `content` is only the board's outline.
	daily = { key = "strongbox_daily", content = { 0.234, 0.273, 0.766, 0.664 }, min = { 340, 320 }, max = { 1100, 560 }, scrim = 1 },
	-- the notice board: the cork board with three pinned parchment notices
	-- measured: the cork inside the wood frame spans x 450..1130, y 170..770 (the three parchment notices sit inside it); the panel covers the whole cork with a
	-- nearly solid plate (scrim) so no pale notice shows between or below the cards and no word sits half on the prop edge
	quests = { key = "strongbox_quests", content = { 0.293, 0.166, 0.736, 0.752 }, min = { 340, 300 }, max = { 760, 640 }, scrim = 0.2 },
	-- the banner hall: the long reward track table
	season = { key = "strongbox_season", content = { 0.04, 0.30, 0.96, 0.92 }, natural = true },
}
M.ORDER = { "rewards", "daily", "quests", "season" }

function M.crop(W, H)
	local iw, ih
	if W / H > M.ASPECT then iw, ih = W, W / M.ASPECT else iw, ih = H * M.ASPECT, H end
	return { x = (W - iw) / 2, y = (H - ih) / 2, w = iw, h = ih }
end

function M.map(f, W, H)
	local c = M.crop(W, H)
	local x0, y0 = c.x + f[1] * c.w, c.y + f[2] * c.h
	local x1, y1 = c.x + f[3] * c.w, c.y + f[4] * c.h
	return { x = math.floor(x0), y = math.floor(y0), w = math.floor(x1 - x0), h = math.floor(y1 - y0) }
end

function M.safe(W, H)
	local top = PanelLayout.STRIP_BOTTOM + 4
	return { x = M.SIDE, y = top, w = math.max(0, W - 2 * M.SIDE), h = math.max(0, H - top - M.BOTTOM) }
end

local function intersect(a, b)
	local x0, y0 = math.max(a.x, b.x), math.max(a.y, b.y)
	local x1, y1 = math.min(a.x + a.w, b.x + b.w), math.min(a.y + a.h, b.y + b.h)
	return { x = x0, y = y0, w = math.max(0, x1 - x0), h = math.max(0, y1 - y0) }
end

local function clampRange(v, lo, hi)
	if lo > hi then return (lo + hi) / 2 end
	return math.max(lo, math.min(hi, v))
end

function M.place(tab, W, H, want)
	local def = M.TABS[tab]
	if not def then return nil end
	W, H = math.max(1, W), math.max(1, H)
	local mapped, safe = M.map(def.content, W, H), M.safe(W, H)
	local out = { tab = tab, key = def.key, image = M.crop(W, H), mapped = mapped, mode = "fill" }
	if def.natural then
		local w, h = math.min(want and want.w or mapped.w, safe.w), math.min(want and want.h or mapped.h, safe.h)
		local cx, cy = mapped.x + mapped.w / 2, mapped.y + mapped.h / 2
		out.rect = { x = math.floor(clampRange(cx - w / 2, safe.x, safe.x + safe.w - w)), y = math.floor(clampRange(cy - h / 2, safe.y, safe.y + safe.h - h)),
			w = math.floor(w), h = math.floor(h) }
		out.mode = "prop"
		return out
	end
	local r = intersect(mapped, safe)
	if def.max then
		local w, h = math.min(r.w, def.max[1]), math.min(r.h, def.max[2])
		r = { x = r.x + math.floor((r.w - w) / 2), y = r.y + math.floor((r.h - h) / 2), w = w, h = h }
	end
	if r.w >= def.min[1] and r.h >= def.min[2] then
		out.rect, out.mode = r, "prop"
	end
	return out
end

return M
