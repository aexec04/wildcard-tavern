--[[
	Shared/Engine/GuideFinder.lua
	"Lost? Tap what confuses you": the picture cards that jump a new player to the right How to Play topic.
	Pure Lua, no Roblox APIs. Client/GuideFinder draws exactly the rects layout() returns; Tests/GuideFinderTests checks them.

	GuideFinder.Cards   list of { id, label (6 words or fewer), emoji, icon = { category, key }, topic (a GuideTopics id),
	                    page (page inside that topic, 1 based), item (optional id or key of an item on that page) }
	GuideFinder.TITLE   the heading above the cards
	GuideFinder.layout(w, h, count?) -> { cols, rows, mode, cellW, cellH, title, subtitle, cells = { { x, y, w, h, icon, text } }, contentW, contentH, scrolls }
	  w, h  the size of the area the finder is drawn in (GuideLayout.finderArea). Picture first: a big 64 px icon on top of the
	        label (mode "top") or to its left (mode "left", short windows). The cards fill the height in 2 to 3 rows; the canvas
	        scrolls down only when the cards cannot fit. Every text is 15 px or more, every card is 44 px or more each way.
]]

local TextFit = require(script.Parent.TextFit)

local M = {}

M.TITLE = "Lost? Tap what confuses you"
M.SUBTITLE = "Tap the one that sounds like you"
M.TEXT_SIZE = 16
M.TITLE_SIZE = 20
M.SUB_SIZE = 15
M.MIN_TAP = 44
M.PAD = 10
M.GAP = 8
M.TITLE_H = 26
M.SUB_H = 22
M.ICON = 64
M.ICON_GAP = 8
M.MIN_CELL_H = 80
M.MAX_CELL_H = 230
M.MIN_CELL_W = 150

-- icon.key names go in the guide_icons art table when painted art exists; the emoji shows until then.
M.Cards = {
	{ id = "play", label = "Not sure what to play", emoji = "🃏", icon = { "guide_icons", "finder_play" }, topic = "hands", page = 1 },
	{ id = "garnish", label = "What is a Garnish?", emoji = "🌿", icon = { "guide_icons", "finder_garnish" }, topic = "garnishes", page = 1 },
	{ id = "lose", label = "Why did I lose?", emoji = "😵", icon = { "guide_icons", "finder_lose" }, topic = "basics", page = 1 },
	{ id = "patrons", label = "What do Patrons do?", emoji = "☕", icon = { "guide_icons", "finder_patrons" }, topic = "patrons", page = 1 },
	{ id = "skip", label = "How do I skip?", emoji = "⏭️", icon = { "guide_icons", "finder_skip" }, topic = "tags", page = 1 },
	{ id = "counter", label = "What is the Counter?", emoji = "🛎️", icon = { "guide_icons", "finder_counter" }, topic = "counter", page = 1 },
	{ id = "mult", label = "What does Mult mean?", emoji = "✖️", icon = { "guide_icons", "finder_mult" }, topic = "patrons", page = 1 },
	{ id = "tips", label = "How do I get more Tips?", emoji = "🪙", icon = { "guide_icons", "finder_tips" }, topic = "patrons", page = 1 },
	{ id = "recipes", label = "What are Recipes?", emoji = "📜", icon = { "guide_icons", "finder_recipes" }, topic = "recipes", page = 1 },
	{ id = "boss", label = "What is a Boss Round?", emoji = "👑", icon = { "guide_icons", "finder_boss" }, topic = "boss", page = 1 },
	{ id = "stamps", label = "What are Stamps?", emoji = "🔖", icon = { "guide_icons", "finder_stamps" }, topic = "stamps", page = 1 },
	{ id = "controls", label = "Which buttons do I press?", emoji = "🎮", icon = { "guide_icons", "finder_controls" }, topic = "controls", page = 1 },
}

local function floor(n) return math.floor(n) end

-- Columns: 4 (3 rows of 12) when each card can be 150 px wide, else 3, else 2.
function M.columns(w)
	for _, cols in ipairs({ 4, 3, 2 }) do
		if floor((w - 2 * M.PAD - M.GAP * (cols - 1)) / cols) >= M.MIN_CELL_W then return cols end
	end
	return 2
end

function M.layout(w, h, count)
	count = count or #M.Cards
	local pad, gap = M.PAD, M.GAP
	local cols = M.columns(w)
	local rows = math.max(1, math.ceil(count / cols))
	local cellW = floor((w - 2 * pad - gap * (cols - 1)) / cols)
	local top = pad + M.TITLE_H + M.SUB_H + gap
	local fillH = floor((h - top - pad - gap * (rows - 1)) / rows)
	-- picture on top when the card is tall enough for it (icon, up to 2 label lines), else beside the label
	local topTextW = cellW - 12
	local maxLines = 1
	for i = 1, count do
		local card = M.Cards[i]
		if card then maxLines = math.max(maxLines, math.min(2, TextFit.lines(card.label, M.TEXT_SIZE, topTextW / 1.12))) end
	end
	local topMinH = 8 + M.ICON + 6 + maxLines * (M.TEXT_SIZE + 4) + 8
	local leftTextW = cellW - 8 - M.ICON - M.ICON_GAP - 8
	local mode, cellH
	if fillH >= topMinH or leftTextW < 90 then
		mode, cellH = "top", math.min(M.MAX_CELL_H, math.max(topMinH, fillH))
	else
		mode, cellH = "left", math.min(M.MAX_CELL_H, math.max(M.MIN_CELL_H, fillH))
	end
	local cells = {}
	for i = 1, count do
		local col, row = (i - 1) % cols, floor((i - 1) / cols)
		local x, y = pad + col * (cellW + gap), top + row * (cellH + gap)
		local card = M.Cards[i]
		if mode == "top" then
			local n = card and math.min(2, TextFit.lines(card.label, M.TEXT_SIZE, topTextW / 1.12)) or 1
			local th = n * (M.TEXT_SIZE + 4)
			local block = M.ICON + 6 + th
			local iy = y + floor((cellH - block) / 2)
			cells[i] = { x = x, y = y, w = cellW, h = cellH,
				icon = { x = x + floor((cellW - M.ICON) / 2), y = iy, w = M.ICON, h = M.ICON },
				text = { x = x + 6, y = iy + M.ICON + 6, w = topTextW, h = th } }
		else
			cells[i] = { x = x, y = y, w = cellW, h = cellH,
				icon = { x = x + 8, y = y + floor((cellH - M.ICON) / 2), w = M.ICON, h = M.ICON },
				text = { x = x + 8 + M.ICON + M.ICON_GAP, y = y + 6, w = leftTextW, h = cellH - 12 } }
		end
	end
	local contentH = top + rows * cellH + (rows - 1) * gap + pad
	return {
		cols = cols, rows = rows, mode = mode, cellW = cellW, cellH = cellH,
		title = { x = pad, y = pad, w = w - 2 * pad, h = M.TITLE_H },
		subtitle = { x = pad, y = pad + M.TITLE_H, w = w - 2 * pad, h = M.SUB_H },
		cells = cells, contentW = w, contentH = contentH, scrolls = contentH > h,
	}
end

return M
