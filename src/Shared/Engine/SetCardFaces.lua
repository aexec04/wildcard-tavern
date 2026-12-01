--[[
	Shared/Engine/SetCardFaces.lua
	Illustrated Card Set card faces, pure and tested. Art category `card_faces` (tools/patron_art), map SetCardFaceArt.lua, keys
	"<setId>__<piece>". Twelve pieces per set:
	  frame                       the whole empty card face (aged themed paper, illustrated border and corner flourishes)
	  ace_spades .. ace_clubs     the large centre ornament of each Ace
	  court_j, court_q, court_k   the Jack, Queen and King of the set
	  pip_spades .. pip_clubs     one painted pip per suit for number cards
	The rank and suit indices stay LIVE TEXT (Client/SetCardFaceLayers), so a wrong rank can never be baked into a picture and the
	colorblind suit marks and the 15 px text floor keep working. A set with no frame id has no face art: every caller keeps today's
	tinted look. A missing piece falls back to the big suit symbol (Ace, court) or a text pip (number card).

	SetCardFaces.images(setId, map)   -> { piece = "rbxassetid://..." } or nil when the set has no frame id
	SetCardFaces.hasArt(setId, map)   -> true when the frame id is recorded
	SetCardFaces.urls(setId, map)     -> list of the set's recorded image urls (the lazy load when the set is equipped)
	SetCardFaces.layout(rank, suit, images, colorblind) -> { index, items, glyphs } in card fractions (see below)
	SetCardFaces.instanceCount(rank, colorblind, images, suit) -> Instances one card face adds under its CardFace frame
]]

local Art = require(script.Parent.SetCardFaceArt)
local PipLayout = require(script.Parent.PipLayout)

local M = {}

M.art = Art -- tests swap this for a fake map
M.PIECES = { "frame", "ace_spades", "ace_hearts", "ace_diamonds", "ace_clubs", "court_j", "court_q", "court_k",
	"pip_spades", "pip_hearts", "pip_diamonds", "pip_clubs" }
M.SUITS = { ["\u{2660}"] = "spades", ["\u{2665}"] = "hearts", ["\u{2666}"] = "diamonds", ["\u{2663}"] = "clubs" }
M.COURT = { J = "court_j", Q = "court_q", K = "court_k" }
M.ASPECT = 1.45 -- card height over width (Client/CardFace)
M.MIN_PIP_PX = 11 -- a painted pip is never drawn smaller than this on the smallest live card (48 wide)
M.MAX_PIP_OVERLAP = 0.15 -- neighbouring pips may touch by at most this share of one pip
M.MAX_PER_CARD = 30 -- Instances one face may add: a painted 10 is 18, a 10 with Colorblind Suits text pips and the letter is 30 (the tinted look draws more)
M.PAPER = { 236, 220, 184 } -- the darkest paper the index ink is tested against (the picture is a lighter aged cream)
M.STROKE = { 244, 232, 204 } -- soft paper-coloured outline round the index text
M.FRAME_CORNER = 8

-- Index layout, card fractions. rank and suit hang from the top-left, bottom is anchored at its bottom-right corner.
M.INDEX = {
	rank = { x = 0.08, y = 0.06, w = 0.36, h = 0.18 },
	suit = { x = 0.08, y = 0.235, w = 0.24, h = 0.12 },
	bottom = { x = 0.92, y = 0.94, w = 0.24, h = 0.12 },
	letter = { x = 0.92, y = 0.07, w = 0.20, h = 0.13 }, -- Colorblind Suits letter, anchored at its top-right corner
}
M.ACE = { x = 0.5, y = 0.53, w = 0.64 } -- square ornament, width as a card fraction
M.COURT_BOX = { x = 0.5, y = 0.53, w = 0.70, h = 0.66 } -- portrait figure, Fit inside this box
M.GLYPH_ACE = { x = 0.5, y = 0.58, w = 0.5, h = 0.32 }

local function good(id)
	return type(id) == "string" and id ~= "" and id ~= "rbxassetid://0"
end

function M.key(setId, piece)
	return tostring(setId) .. "__" .. tostring(piece)
end

function M.piece(setId, piece, map)
	local id = (map or M.art)[M.key(setId, piece)]
	if good(id) then return id end
	return nil
end

function M.hasArt(setId, map)
	return setId ~= nil and M.piece(setId, "frame", map) ~= nil
end

function M.images(setId, map)
	if not M.hasArt(setId, map) then return nil end
	local out = {}
	for _, p in ipairs(M.PIECES) do
		local id = M.piece(setId, p, map)
		if id then out[p] = id end
	end
	return out
end

function M.urls(setId, map)
	local imgs = M.images(setId, map)
	local list = {}
	if imgs then
		for _, p in ipairs(M.PIECES) do if imgs[p] then list[#list + 1] = imgs[p] end end
	end
	return list
end

-- Side of one painted pip as a share of the card WIDTH (the picture is square): big on low ranks, 0.23 on 7 to 10 so it still
-- measures 11 px on the smallest live card while keeping neighbouring pips apart.
function M.pipSide(rankText)
	local n = tonumber(rankText)
	if n and n >= 7 then return 0.23 end
	return 0.25
end

-- layout(rankText, suitText, images, colorblind)
--   index   the three label boxes (plus letter when colorblind), card fractions
--   items   ImageLabels: { name, piece, x, y, w, h } centre anchored fractions
--   glyphs  text symbols that stand in for a missing picture: { name, x, y, w, h }
function M.layout(rankText, suitText, images, colorblind)
	images = images or {}
	local suit = M.SUITS[suitText]
	local out = { index = M.INDEX, items = {}, glyphs = {} }
	local function glyph(name, x, y, w, h) out.glyphs[#out.glyphs + 1] = { name = name, x = x, y = y, w = w, h = h } end
	if rankText == "A" then
		if suit and images["ace_" .. suit] then
			out.items[1] = { name = "SetFaceAce", piece = "ace_" .. suit, x = M.ACE.x, y = M.ACE.y, w = M.ACE.w, h = M.ACE.w / M.ASPECT }
		else
			glyph("CenterSuit", M.GLYPH_ACE.x, M.GLYPH_ACE.y, M.GLYPH_ACE.w, M.GLYPH_ACE.h)
		end
	elseif M.COURT[rankText] then
		if images[M.COURT[rankText]] then
			local b = M.COURT_BOX
			out.items[1] = { name = "SetFaceCourt", piece = M.COURT[rankText], x = b.x, y = b.y, w = b.w, h = b.h }
		else
			glyph("CenterSuit", M.GLYPH_ACE.x, M.GLYPH_ACE.y, M.GLYPH_ACE.w, M.GLYPH_ACE.h)
		end
	else
		local pips = PipLayout.pips(rankText)
		if pips then
			local side = M.pipSide(rankText)
			local painted = suit and images["pip_" .. suit] and not colorblind -- Colorblind Suits draws text pips in the per suit ink
			for i, p in ipairs(pips) do
				if painted then
					out.items[#out.items + 1] = { name = "SetFacePip" .. i, piece = "pip_" .. suit, x = p.x, y = p.y, w = side, h = side / M.ASPECT }
				else
					glyph("Pip" .. i, p.x, p.y, PipLayout.SIZE.w, PipLayout.SIZE.h)
				end
			end
		else
			glyph("CenterSuit", M.GLYPH_ACE.x, M.GLYPH_ACE.y, M.GLYPH_ACE.w, M.GLYPH_ACE.h)
		end
	end
	return out
end

-- frame ImageLabel + its UICorner, one ImageLabel per picture, a TextLabel + UITextSizeConstraint per text symbol and index label
function M.instanceCount(rankText, colorblind, images, suitText)
	local l = M.layout(rankText, suitText or "\u{2660}", images, colorblind)
	local n = 2 + #l.items + 2 * #l.glyphs + 6
	if colorblind then n = n + 2 end
	return n
end

return M
