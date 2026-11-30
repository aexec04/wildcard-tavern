-- StoreLayout: the numbers of the Tavern Store panel (Client/StorePanel), so a test can check them at any screen size.
-- The panel is drawn 820 x 432 and shrunk by one UIScale to fit the screen; every control is a child of it.
local StoreLayout = {}

StoreLayout.PANEL_W, StoreLayout.PANEL_H = 820, 478 -- cards end at y 454, so 24 px of margin under them
StoreLayout.FIT_W, StoreLayout.FIT_H = 860, 556 -- the screen the panel needs, margin included
StoreLayout.SCALE_MIN, StoreLayout.SCALE_MAX = 0.5, 1
StoreLayout.CARD_W, StoreLayout.CARD_H, StoreLayout.CARD_GAP = 180, 376, 14
StoreLayout.ROW_X, StoreLayout.ROW_Y, StoreLayout.ROW_PAD = 15, 78, 30 -- row left, top, and total side padding (15 each)
StoreLayout.BUTTON_H, StoreLayout.CLOSE_W, StoreLayout.CLOSE_BOTTOM = 44, 160, 12
StoreLayout.MAX_CARDS = 4
-- Button looks: Owned, Info and Coming soon use the brown plate with cream text; Buy and the Studio free state use green with cream text.
StoreLayout.BUTTON = {
	textSize = 16,
	plate = { fill = { 60, 42, 26 }, text = { 235, 220, 190 } },
	buy = { fill = { 40, 100, 50 }, text = { 235, 220, 190 } },
}

-- On a small screen (the panel shrunk below this scale) the card drops its perk list: the chips and the description already say what it holds,
-- so the remaining words stay as large as the screen allows.
StoreLayout.COMPACT_BELOW = 0.8
function StoreLayout.showPerks(scale) return (scale or 1) >= StoreLayout.COMPACT_BELOW end

function StoreLayout.scale(screenW, screenH)
	local s = math.min(screenW / StoreLayout.FIT_W, screenH / StoreLayout.FIT_H)
	return math.max(StoreLayout.SCALE_MIN, math.min(StoreLayout.SCALE_MAX, s))
end

-- plate height in panel pixels that still measures 44 px on screen after the panel is shrunk by `scale`
function StoreLayout.touchH(scale)
	return math.max(StoreLayout.BUTTON_H, math.ceil(StoreLayout.BUTTON_H / math.max(0.01, scale or 1) - 0.0001))
end

-- width of a row of n cards
function StoreLayout.rowWidth(n)
	if n <= 0 then return 0 end
	return n * StoreLayout.CARD_W + (n - 1) * StoreLayout.CARD_GAP
end

-- rects inside the panel (panel pixels, before the UIScale): row, the Buy plate of a card (card relative), Close
-- Card, top to bottom: tag pill, icon well, name, description, reward chips, perks, price line, Buy plate.
StoreLayout.CHIP_H, StoreLayout.CHIP_GAP, StoreLayout.CHIP_MAX_W = 34, 4, 56
function StoreLayout.chipRects(n)
	local L = StoreLayout
	local inner = L.CARD_W - 20
	local out = {}
	if n <= 0 then return out end
	local w = math.min(L.CHIP_MAX_W, math.floor((inner - (n - 1) * L.CHIP_GAP) / n))
	local total = n * w + (n - 1) * L.CHIP_GAP
	local x0 = 10 + math.floor((inner - total) / 2)
	for i = 1, n do out[i] = { x = x0 + (i - 1) * (w + L.CHIP_GAP), y = 196, w = w, h = L.CHIP_H } end
	return out
end

function StoreLayout.rects(scale)
	local L = StoreLayout
	local bh = L.touchH(scale)
	return {
		row = { x = L.ROW_X, y = L.ROW_Y, w = L.PANEL_W - L.ROW_PAD, h = L.CARD_H },
		tag = { x = 30, y = 8, w = L.CARD_W - 60, h = 24 },
		well = { x = (L.CARD_W - 72) / 2, y = 36, w = 72, h = 72 },
		name = { x = 8, y = 112, w = L.CARD_W - 16, h = 26 },
		desc = { x = 10, y = 138, w = L.CARD_W - 20, h = 54 },
		chips = L.chipRects(3),
		buy = { x = 18, y = L.CARD_H - 4 - bh, w = L.CARD_W - 36, h = bh },
		price = { x = 8, y = math.min(L.CARD_H - 84, L.CARD_H - 4 - bh - 24), w = L.CARD_W - 16, h = 20 }, -- rides up with a tall plate on a small screen
		perks = { x = 10, y = 234, w = L.CARD_W - 20, h = 54 },
		close = { x = (L.PANEL_W - L.CLOSE_W) / 2, y = L.PANEL_H - L.CLOSE_BOTTOM - bh, w = L.CLOSE_W, h = bh },
	}
end

-- ===== Phone layout (a window under FIT_W x FIT_H) =====
-- The wide panel is shrunk by one UIScale to fit, which made its 15 px words read 7 to 11 px on a phone. Under 860 x 556 the panel is instead
-- a full width page below the tab strip: a sticky header (title, category tabs, the 44 px round X) over one vertical ScrollingFrame of
-- offer cards, at scale 1, so every word keeps its size. Cards: icon, name, one line promise, at most three perk lines, price and a 44 px Buy plate.
local PanelLayout = require(script.Parent.PanelLayout)
StoreLayout.PHONE_PAD, StoreLayout.PHONE_GAP, StoreLayout.PHONE_MIN_COL = 12, 10, 270
StoreLayout.PHONE_HEADER_H, StoreLayout.PHONE_TAB_H, StoreLayout.PHONE_CARD_H = 60, 44, 226
StoreLayout.PHONE_NOTE_H = 56 -- the fairness line: three 15 px lines at the narrowest width
StoreLayout.TABS = { { id = "all", text = "All" }, { id = "cosmetic", text = "Cosmetic" }, { id = "convenience", text = "Convenience" } }

function StoreLayout.isPhone(screenW, screenH)
	return screenW < StoreLayout.FIT_W or screenH < StoreLayout.FIT_H
end

-- width of a tab plate: 16 px bold words (about 9 px a letter) plus 14 px each side, never under 64
function StoreLayout.tabWidth(text) return math.max(64, math.ceil(#text * 9) + 28) end
function StoreLayout.tabRects()
	local out, x = {}, 0
	for i, t in ipairs(StoreLayout.TABS) do
		local w = StoreLayout.tabWidth(t.text)
		out[i] = { id = t.id, text = t.text, x = x, y = 0, w = w, h = StoreLayout.PHONE_TAB_H }
		x = x + w + 8
	end
	return out, math.max(0, x - 8)
end

-- parts of one phone card (card relative): icon well, tag pill, name, promise, perks (3 lines), price line, Buy plate
function StoreLayout.phoneCard(cardW)
	local H = StoreLayout.PHONE_CARD_H
	return {
		w = cardW, h = H,
		well = { x = 10, y = 22, w = 56, h = 56 },
		tag = { x = 74, y = 8, w = math.min(112, cardW - 84), h = 24 },
		name = { x = 74, y = 32, w = cardW - 84, h = 26 },
		desc = { x = 74, y = 58, w = cardW - 84, h = 22 },
		perks = { x = 10, y = 86, w = cardW - 20, h = 60 },
		price = { x = 10, y = 150, w = cardW - 20, h = 20 },
		buy = { x = 10, y = 174, w = cardW - 20, h = StoreLayout.BUTTON_H },
	}
end

-- Everything for a window of screenW x screenH (the ScreenGui, already inside the safe area) holding n cards. Rects are panel relative except the
-- cards, which are canvas relative. Header (sticky, 60 px): title, the round X; the tabs share that row when the window is wide and short
-- (landscape phone) and take their own 44 px row under it otherwise.
function StoreLayout.phone(screenW, screenH, n)
	local L = StoreLayout
	n = math.max(0, n or 0)
	local top = PanelLayout.STRIP_BOTTOM + 2 -- below the tab strip, like every full screen page
	local panel = { x = 0, y = top, w = screenW, h = math.max(0, screenH - top) }
	local pad, gap = L.PHONE_PAD, L.PHONE_GAP
	local inline = screenW >= 600 and screenH < 500
	local x = { x = panel.w - 52, y = 8, w = 44, h = 44 }
	local tabW = select(2, L.tabRects())
	local title, tabs, contentTop
	if inline then
		title = { x = pad, y = 8, w = 190, h = 44, size = 20 }
		local tx = title.x + title.w + 8
		tabs = { x = tx, y = 8, w = math.max(0, x.x - 8 - tx), h = 44, canvasW = tabW }
		contentTop = L.PHONE_HEADER_H
	else
		title = { x = pad, y = 8, w = x.x - 8 - pad, h = 44, size = 22 }
		tabs = { x = pad, y = L.PHONE_HEADER_H, w = panel.w - 2 * pad, h = 44, canvasW = tabW }
		contentTop = L.PHONE_HEADER_H + 44 + 4
	end
	local cols = math.max(1, math.min(3, math.floor((screenW - 2 * pad + gap) / (L.PHONE_MIN_COL + gap))))
	local cardW = math.floor((screenW - 2 * pad - (cols - 1) * gap) / cols)
	local scroll = { x = 0, y = contentTop, w = panel.w, h = math.max(0, panel.h - contentTop) }
	local note = { x = pad, y = 8, w = screenW - 2 * pad, h = L.PHONE_NOTE_H }
	local startY = note.y + note.h + 8
	local cards = {}
	for i = 1, n do
		local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
		cards[i] = { x = pad + c * (cardW + gap), y = startY + r * (L.PHONE_CARD_H + gap), w = cardW, h = L.PHONE_CARD_H }
	end
	local rows = math.ceil(n / cols)
	local canvasH = startY + (rows > 0 and rows * L.PHONE_CARD_H + (rows - 1) * gap or 0) + 16
	return { panel = panel, title = title, x = x, tabs = tabs, scroll = scroll, note = note, cols = cols, cardW = cardW, cards = cards,
		canvasH = canvasH, inline = inline, parts = L.phoneCard(cardW), key = "phone" .. cols .. "x" .. cardW }
end

return StoreLayout
