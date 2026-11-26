--[[
	Shared/Engine/CardFaceArt.lua
	Picks the neutral card face picture: the painted ivory face (PlaySceneArt card_face_ivory_b) when its
	Image id is recorded, else "" so the card draws its flat ivory fill. Never doubles the rbxassetid:// prefix.
]]
local CardFaceArt = {}

CardFaceArt.KEY = "card_face_ivory_b"
CardFaceArt.FLAT_IVORY = { 250, 245, 235 }

-- The 1024x1536 picture has an opaque near-white checker margin about 54 px wide outside its gold border (measured
-- from art-wip/play_scene/card_face_ivory_b.png); drawing it whole shows pale square blocks at the card corners.
-- The ImageLabel shows only the inside of this crop.
CardFaceArt.SIZE = { 1024, 1536 }
CardFaceArt.CROP = 60
CardFaceArt.CORNER_RADIUS = 6

function CardFaceArt.rect()
	local c, s = CardFaceArt.CROP, CardFaceArt.SIZE
	return { x = c, y = c, w = s[1] - 2 * c, h = s[2] - 2 * c }
end

function CardFaceArt.resolve(map)
	local raw = type(map) == "table" and map[CardFaceArt.KEY] or nil
	if type(raw) ~= "string" then return "" end
	local digits = raw:match("(%d+)$")
	if not digits or digits == "0" then return "" end
	return "rbxassetid://" .. digits
end

-- True when a set skin should show the ivory face alone: a neutral skin (Classic Tavern or any set without its
-- own face style) and a recorded face id. Such a skin draws no SetSkinPaper, SetSkinCourt or SetSkinFrame.
function CardFaceArt.ivoryAlone(skin, faceId)
	return type(skin) == "table" and (skin.neutral == true or skin.classicFace == true or skin.themedFace == true) and type(faceId) == "string" and faceId ~= ""
end

-- Index layout for the ivory face drawn alone (card fractions). The picture's thin inner border sits about 5 percent in,
-- so the rank starts just inside it at the top-left corner, the small suit under it, a large centre pip, and the
-- small suit again at the bottom-right. Rows never overlap: rank 0.06 to 0.25, suit 0.245 to 0.36, pip 0.38 to 0.76,
-- bottom suit 0.825 to 0.94. (The themed sets keep SkinSlice.indexLayout, measured from their own frames.)
CardFaceArt.IVORY_LAYOUT = {
	rank = { x = 0.07, y = 0.055, w = 0.40, h = 0.205 },
	suit = { x = 0.07, y = 0.255, w = 0.26, h = 0.13 },
	bottom = { x = 0.93, y = 0.945, w = 0.22, h = 0.13 }, -- anchored at its bottom-right corner
	center = { x = 0.5, y = 0.595, w = 0.64, h = 0.40 }, -- anchored at its centre
}

-- Concept T parchment: a warm cream paper (the picture is multiplied by BASE) with a darker rim fading in over the first and last
-- 18 percent of the card height (one Color-only UIGradient, never Transparency). Reference cards are aged paper, not white.
CardFaceArt.PARCHMENT = { base = { 240, 220, 168 }, edge = { 214, 184, 136 }, fade = 0.18 } -- base sampled from the reference cards (about 246, 225, 170)

-- keypoints { position, { r, g, b } } of the single vertical gradient
function CardFaceArt.shadeStops()
	local P = CardFaceArt.PARCHMENT
	return { { 0, P.edge }, { P.fade, P.base }, { 1 - P.fade, P.base }, { 1, P.edge } }
end

return CardFaceArt
