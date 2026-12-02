--[[
	Shared/Engine/ChoiceSceneLayout.lua
	Pure numbers for the run-start Choice screens (Choose your first Patron, Choose a blessing, event cards),
	drawn by Client/ChoicePanel.lua as a painted scene: the tavern room painting under ONE smooth scrim, a
	brass-edged title plate, framed paper cards standing on the table, a round medallion per option, candle glow
	at both sides. Tested in EngineTests ("Choice scene").

	  ChoiceSceneLayout.PALETTE        colours as {r,g,b}
	  ChoiceSceneLayout.PLATES         every text-on-fill pair, so a test can check 4.5:1
	  ChoiceSceneLayout.cardSpots(w, h, count, cardW, cardH)   card centres standing on the table
	  ChoiceSceneLayout.fit(w, h, across)       -> scale, compact, cardH   the panel's UIScale for a screen (ChoicePanel.fit uses it)
	  ChoiceSceneLayout.rects(w, h, across)     -> { scale, header, body }  where the title plate and the cards stand, in screen px
]]

local ChoiceSceneLayout = {}

ChoiceSceneLayout.PALETTE = {
	paper = { 238, 222, 186 },
	paperDecline = { 214, 198, 160 },
	ink = { 48, 32, 18 },
	bless = { 34, 84, 40 },
	curse = { 130, 38, 30 },
	plate = { 44, 32, 22 },
	plateText = { 252, 240, 214 },
	brass = { 200, 160, 84 },
	buttonGreen = { 46, 98, 52 },
	buttonBrown = { 86, 58, 30 },
	buttonText = { 252, 244, 224 },
	scrim = { 14, 10, 6 },
}

-- { name, text colour key, fill colour key }
ChoiceSceneLayout.PLATES = {
	{ "title", "plateText", "plate" },
	{ "subtitle", "plateText", "plate" },
	{ "cardName", "ink", "paper" },
	{ "cardBlessing", "bless", "paper" },
	{ "cardCurse", "curse", "paper" },
	{ "cardInk", "ink", "paperDecline" },
	{ "choose", "buttonText", "buttonGreen" },
	{ "decline", "buttonText", "buttonBrown" },
}

-- Soft radial: many faint rings, never one disc with a visible edge.
-- Cards stand in one row on the table, centred, in the lower part of the screen.
function ChoiceSceneLayout.cardSpots(w, h, count, cardW, cardH)
	local gap = 22
	local total = count * cardW + (count - 1) * gap
	local x0 = (w - total) / 2 + cardW / 2
	local y = math.min(h - cardH / 2 - 24, h * 0.62)
	local spots = {}
	for i = 1, count do
		spots[i] = { x = x0 + (i - 1) * (cardW + gap), y = y }
	end
	return spots
end

-- The holder (title plate, subtitle, card row) is 230 px cards, 20 px apart, FULL_H or COMPACT_H tall plus 196, scaled by one UIScale.
ChoiceSceneLayout.CARD_W, ChoiceSceneLayout.CARD_GAP = 230, 20
ChoiceSceneLayout.FULL_H, ChoiceSceneLayout.COMPACT_H = 300, 240
ChoiceSceneLayout.HOLDER_EXTRA = 196
ChoiceSceneLayout.PLAQUE_W = 520
ChoiceSceneLayout.HEADER_H = 86 -- title plate (0 to 44) and subtitle plate (52 to 86)
ChoiceSceneLayout.BODY_TOP = 60 -- the card row starts at 60 (no subtitle) or 100
ChoiceSceneLayout.CENTRE_DROP = 24 -- the holder sits 24 px below the screen centre

function ChoiceSceneLayout.fit(w, h, across)
	across = math.max(3, across or 3)
	local L = ChoiceSceneLayout
	local wide = w / (L.CARD_W * across + L.CARD_GAP * (across - 1) + 40)
	local compact = math.min(wide, h / (L.FULL_H + 190)) < 0.95
	local cardH = compact and L.COMPACT_H or L.FULL_H
	local scale = math.max(0.5, math.min(1.2, math.min(wide, h / (cardH + 190))))
	return scale, compact, cardH
end

local function inflate(r, by)
	return { x = r.x - by, y = r.y - by, w = r.w + 2 * by, h = r.h + 2 * by }
end

-- Screen rects (px) of the title block and of the card body, with the 3 px brass stroke and a pixel of slack included.
function ChoiceSceneLayout.rects(w, h, across)
	local L = ChoiceSceneLayout
	across = math.max(3, across or 3)
	local scale, _, cardH = L.fit(w, h, across)
	local holderW = L.CARD_W * across + L.CARD_GAP * (across - 1)
	local holderH = cardH + L.HOLDER_EXTRA
	local cx, cy = w / 2, h / 2 + L.CENTRE_DROP
	local left, top = cx - holderW * scale / 2, cy - holderH * scale / 2
	local pad = math.ceil(3 * scale) + 1
	return {
		scale = scale,
		header = inflate({ x = cx - L.PLAQUE_W * scale / 2, y = top, w = L.PLAQUE_W * scale, h = L.HEADER_H * scale }, pad),
		body = inflate({ x = left, y = top + L.BODY_TOP * scale, w = holderW * scale, h = (holderH - L.BODY_TOP) * scale }, 1),
	}
end

return ChoiceSceneLayout
