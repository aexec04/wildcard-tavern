--[[
	Engine/RoadChoiceLayout.lua
	One pure layout for the "Choose your road" screen (Client/RoadChoice draws it) and for the "Night N cleared" toast
	(Client/MapBeat places it). Tests call the same function at 1920x1080, 1280x720, 844x390 and 390x844. No Roblox types.

	compute(vw, vh, texts) -> layout, all numbers in pixels.
	  texts = list (one per road) of { name, hint, reward } strings; row heights come from how many lines they need.
	  toast    { x, y, w, h }  screen coords, top left band above the panel: never overlaps the panel or Round Select's title
	  night    { x, y, w, h }  the persistent "Night N" label, top right band
	  panel    { x, y, w, h }  screen coords
	  title, subtitle (nil when short), later, scroller   panel-relative rects
	  scroll   true when the cards do not fit side by side: the scroller moves sideways and canvasW is the card strip width
	  cards[i] { x, y, w, h, art, name, desc, reward, button }   x is inside the canvas, the rest are card-relative
	  lines    { name, desc, reward }  line counts used for the row heights
	  overflow true when the art would have to be smaller than ART_MIN (a test failure, never expected)
	Text is never smaller than 15 px, buttons are 44 px tall. Line counts use a pessimistic character width, so a text that
	the layout says fits will fit with the real font.
]]
local M = {}

M.TEXT = 15
M.NAME_SIZE = 19
M.TITLE_SIZE = 24
M.BUTTON_H = 44
M.TOAST_H = 36
M.TOAST_BAND = 52
M.ART_MIN = 56
M.CARD_MIN_W = 240
M.CARD_MAX_W = 340
M.SCROLL_CARD_W = 260
M.GAP = 12
M.MARGIN = 12

local function charW(size, bold) return size * (bold and 0.62 or 0.58) end

-- Greedy word wrap with the pessimistic width; a single word longer than the line counts as breaking across lines.
function M.lines(text, width, size, bold)
	text = tostring(text or "")
	if text == "" then return 1 end
	local per = math.max(1, math.floor(width / charW(size, bold)))
	local count, cur = 1, 0
	for word in text:gmatch("%S+") do
		local len = #word
		if cur == 0 then
			cur = len
		elseif cur + 1 + len <= per then
			cur = cur + 1 + len
		else
			count = count + 1
			cur = len
		end
		while cur > per do
			count = count + 1
			cur = cur - per
		end
	end
	return count
end

local function lineH(size) return size + 4 end

function M.compute(vw, vh, texts)
	vw, vh = math.max(1, math.floor(vw)), math.max(1, math.floor(vh))
	texts = type(texts) == "table" and texts or {}
	local n = math.max(1, #texts)
	local L = { cards = {}, lines = { name = 1, desc = 1, reward = 1 } }
	local compactH = vh < 500
	local pad = compactH and 8 or 14
	local gap = M.GAP
	local narrow = vw < 560 -- phone in portrait: Decide later goes under the cards

	-- width: three cards side by side when each gets at least CARD_MIN_W, else one strip that scrolls sideways
	local maxPanelW = math.min(vw - 2 * M.MARGIN, 1120)
	local cwFit = math.floor((maxPanelW - 2 * pad - gap * (n - 1)) / n)
	local cw, panelW
	if cwFit >= M.CARD_MIN_W then
		cw = math.min(cwFit, M.CARD_MAX_W)
		panelW = n * cw + gap * (n - 1) + 2 * pad
		L.scroll = false
	else
		cw = M.SCROLL_CARD_W
		panelW = maxPanelW
		L.scroll = true
	end
	local inner = panelW - 2 * pad
	local textW = cw - 24

	for _, t in ipairs(texts) do
		L.lines.name = math.max(L.lines.name, M.lines(t.name, textW, M.NAME_SIZE, true))
		L.lines.desc = math.max(L.lines.desc, M.lines(t.hint, textW, M.TEXT, false))
		L.lines.reward = math.max(L.lines.reward, M.lines(t.reward, textW, M.TEXT, true))
	end
	local nameH = L.lines.name * lineH(M.NAME_SIZE)
	local descH = L.lines.desc * lineH(M.TEXT)
	local rewardH = L.lines.reward * lineH(M.TEXT)
	local fixed = 8 + 6 + nameH + 2 + descH + 4 + rewardH + 6 + M.BUTTON_H + 8 -- everything but the art

	local showSub = vh >= 600
	local titleH = 34
	local subH = showSub and 24 or 0
	local headerH = titleH + subH
	local laterW, laterH = 140, M.BUTTON_H
	local bottomH = narrow and (laterH + gap) or 0
	if not narrow and not showSub then headerH = math.max(headerH, laterH) end
	local scrollBar = L.scroll and 14 or 0

	local avail = vh - M.TOAST_BAND - M.MARGIN - (2 * pad + headerH + gap + bottomH + scrollBar)
	local artNat = 130
	local cardH = math.min(fixed + artNat + (avail > fixed + artNat + 30 and 30 or 0), avail)
	local artH = cardH - fixed
	if artH < M.ART_MIN then L.overflow = true end

	local panelH = 2 * pad + headerH + gap + cardH + scrollBar + bottomH
	local py = M.TOAST_BAND + math.floor((vh - M.TOAST_BAND - M.MARGIN - panelH) / 2)
	L.panel = { x = math.floor((vw - panelW) / 2), y = py, w = panelW, h = panelH }
	-- The top band holds the toast at the left and the Night label at the right; neither is over the panel, and the toast
	-- (x 8..178) stays clear of Round Select's own title, which starts at x 180.
	L.toast = { x = 8, y = 8, w = 170, h = M.TOAST_H }
	L.night = { x = vw - 8 - 150, y = 8, w = 150, h = M.TOAST_H }

	local titleW = narrow and inner or (inner - laterW - 8)
	L.title = { x = pad, y = pad, w = titleW, h = titleH }
	if showSub then L.subtitle = { x = pad, y = pad + titleH, w = titleW, h = subH } end
	if narrow then
		L.later = { x = math.floor((panelW - laterW) / 2), y = panelH - pad - laterH, w = laterW, h = laterH }
	else
		L.later = { x = panelW - pad - laterW, y = pad, w = laterW, h = laterH }
	end
	L.scroller = { x = pad, y = pad + headerH + gap, w = inner, h = cardH + scrollBar }
	L.canvasW = n * cw + gap * (n - 1)
	if not L.scroll then L.scroller.w = L.canvasW end
	L.scroller.x = math.floor((panelW - L.scroller.w) / 2)
	L.cardH, L.cardW = cardH, cw

	for i = 1, n do
		local y = 8
		local art = { x = 8, y = y, w = cw - 16, h = artH }
		y = y + artH + 6
		local name = { x = 12, y = y, w = textW, h = nameH }
		y = y + nameH + 2
		local desc = { x = 12, y = y, w = textW, h = descH }
		y = y + descH + 4
		local reward = { x = 12, y = y, w = textW, h = rewardH }
		L.cards[i] = {
			x = (i - 1) * (cw + gap), y = 0, w = cw, h = cardH,
			art = art, name = name, desc = desc, reward = reward,
			button = { x = 8, y = cardH - 8 - M.BUTTON_H, w = cw - 16, h = M.BUTTON_H },
		}
	end
	return L
end

-- The toast words: short, never names a road.
function M.toastText(cleared)
	return string.format("Night %d cleared", math.max(1, math.floor(tonumber(cleared) or 1)))
end

function M.nightText(night)
	return string.format("Night %d", math.max(1, math.floor(tonumber(night) or 1)))
end

M.SUBTITLE = "The road splits. Pick one."
M.TITLE = "Choose your road"


return M
