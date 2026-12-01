--[[
	Shared/Engine/GuideFinder.lua
	"Lost? Tap what confuses you": the picture cards that jump a new player to the right How to Play topic.
	Pure Lua, no Roblox APIs. Client/GuideFinder draws exactly the rects layout() returns; Tests/GuideFinderTests checks them.

	GuideFinder.Cards   list of { id, label (6 words or fewer), emoji, icon = { category, key }, topic (a GuideTopics id),
	                    page (page inside that topic, 1 based), item (optional id or key of an item on that page) }
	GuideFinder.TITLE   the heading above the cards
	GuideFinder.layout(w, h, count?) -> { cols, cellW, cellH, title, cells = { { x, y, w, h, icon, text } }, contentW, contentH, scrolls }
	  w, h  the size of the area the finder is drawn in (the guide body). Cards sit in a grid on a canvas that scrolls
	        down when contentH is taller than h. Every text is 15 px or more, every card is 44 px or more each way.
]]

local TextFit = require(script.Parent.TextFit)

local M = {}

M.TITLE = "Lost? Tap what confuses you"
M.TEXT_SIZE = 15
M.TITLE_SIZE = 17
M.MIN_TAP = 44
M.PAD = 10
M.GAP = 8
M.TITLE_H = 36
M.ICON = 40
M.ICON_GAP = 8
M.MIN_CELL_H = 64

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

function M.columns(w)
	if w >= 900 then return 4 end
	if w >= 560 then return 3 end
	if w >= 260 then return 2 end
	return 1
end

function M.layout(w, h, count)
	count = count or #M.Cards
	local pad, gap = M.PAD, M.GAP
	local cols = M.columns(w)
	local cellW = floor((w - 2 * pad - gap * (cols - 1)) / cols)
	local textX = pad + M.ICON + M.ICON_GAP
	local textW = cellW - textX - pad
	local cellH = M.MIN_CELL_H
	for i = 1, count do
		local card = M.Cards[i]
		if card then
			local lines = TextFit.lines(card.label, M.TEXT_SIZE, textW / 1.12)
			cellH = math.max(cellH, lines * (M.TEXT_SIZE + 4) + 16)
		end
	end
	local rows = math.max(1, math.ceil(count / cols))
	local top = pad + M.TITLE_H + gap
	local cells = {}
	for i = 1, count do
		local col, row = (i - 1) % cols, floor((i - 1) / cols)
		local x, y = pad + col * (cellW + gap), top + row * (cellH + gap)
		cells[i] = {
			x = x, y = y, w = cellW, h = cellH,
			icon = { x = x + 8, y = y + floor((cellH - M.ICON) / 2), w = M.ICON, h = M.ICON },
			text = { x = x + textX, y = y + 6, w = textW, h = cellH - 12 },
		}
	end
	local contentH = top + rows * cellH + (rows - 1) * gap + pad
	return {
		cols = cols, rows = rows, cellW = cellW, cellH = cellH,
		title = { x = pad, y = pad, w = w - 2 * pad, h = M.TITLE_H },
		cells = cells, contentW = w, contentH = contentH, scrolls = contentH > h,
	}
end

return M
