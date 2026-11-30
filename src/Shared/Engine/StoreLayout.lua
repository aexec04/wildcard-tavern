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

return StoreLayout
