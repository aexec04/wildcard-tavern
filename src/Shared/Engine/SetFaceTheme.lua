--[[
	Shared/Engine/SetFaceTheme.lua
	Per Card Set card FACE theme, pure and tested. Every themed set draws a code-built readable face (strong pastel paper,
	large dark rank and pips, the painted court figure on top, calm centre) and expresses its theme with code only:
	  paper    the face paper, a strong pastel of the set (code-drawn face, ink and pips are drawn in code too)
	  rim      the colour the paper fades to over the outer 18 percent of the card (a soft frosted or glowing edge, one Color gradient)
	  ink      index and pip ink { black, red }, at least 4.5:1 on the paper and on the paper halfway to the rim
	  edge     colour of the themed border drawn just inside the painted border
	  accent   colour of the two corner ornaments (top-right and bottom-left, the corners the index leaves free)
	  shape    motif drawn from at most 3 plain Frames: snow crystal flame flag moon star leaf wave peak sun lantern buoy goblet wheat
	  select   the rim colour of a selected hand card
	  double   a second thin border inside the first
	  thick    border thickness in pixels
	Court cards and Aces draw their ornaments larger (the small themed motif).
	The default set (Classic Tavern) has no theme: M.of returns nil and the clean classic face is drawn untouched.

	M.of(setId)             -> theme table or nil (nil for the default, an unknown id or nil)
	M.ids()                 -> list of themed set ids
	M.contrast(theme)       -> { red, black, redMid, blackMid } ink ratios on the live paper and on the paper where the corner index sits (inside the rim fade)
	M.faceFill(setId)       -> the LIVE card face fill (Client/CardFace draws exactly this): { transparency = 0, paper, rim, stops, fade }
	M.faceContrast(setId)   -> { red, black, redIndex, blackIndex, worst } measured on faceFill, the numbers the tests pin
	M.passes(theme)         -> true when both ratios reach M.MIN_CONTRAST
	M.paperOf(setId)        -> { r, g, b } the paper as drawn on the ivory card picture (previews), the plain ivory when unthemed
	M.heroLook(look, setId) -> the CardSetsRoom ivory card look with this theme's paper, edge and accent
	M.ornamentScale(rank)   -> 1 for number cards, 1.2 for A, K, Q and J
]]

local M = {}

M.MIN_CONTRAST = 4.5
M.ART = { 250, 245, 235 } -- the ivory card picture the paper colour multiplies
M.IVORY = { 246, 236, 214 }

M.THEMES = {
	winter_evening = { paper = { 226, 241, 255 }, rim = { 150, 196, 240 }, ink = { black = { 14, 38, 84 }, red = { 122, 14, 24 } }, edge = { 62, 120, 190 }, accent = { 150, 200, 240 }, shape = "snow", double = true, thick = 2, select = { 120, 180, 240 } },
	festival_night = { paper = { 255, 214, 168 }, rim = { 240, 140, 72 }, ink = { black = { 70, 24, 10 }, red = { 122, 14, 24 } }, edge = { 205, 90, 30 }, accent = { 200, 40, 70 }, shape = "flag", double = false, thick = 3, select = { 240, 140, 72 } },
	closing_time = { paper = { 238, 218, 186 }, rim = { 180, 140, 100 }, ink = { black = { 44, 26, 14 }, red = { 122, 14, 24 } }, edge = { 96, 60, 34 }, accent = { 160, 112, 62 }, shape = "moon", double = false, thick = 3, select = { 190, 140, 80 } },
	golden_gala = { paper = { 255, 232, 150 }, rim = { 226, 176, 60 }, ink = { black = { 58, 36, 6 }, red = { 122, 14, 24 } }, edge = { 170, 120, 14 }, accent = { 224, 176, 40 }, shape = "star", double = true, thick = 2, select = { 236, 184, 40 } },
	meadow_picnic = { paper = { 212, 240, 184 }, rim = { 120, 190, 96 }, ink = { black = { 20, 56, 24 }, red = { 122, 14, 24 } }, edge = { 58, 128, 52 }, accent = { 226, 104, 130 }, shape = "leaf", double = false, thick = 3, select = { 90, 170, 70 } },
	riverside_evening = { paper = { 190, 232, 232 }, rim = { 90, 180, 190 }, ink = { black = { 10, 52, 64 }, red = { 122, 14, 24 } }, edge = { 24, 112, 124 }, accent = { 120, 84, 170 }, shape = "wave", double = false, thick = 3, select = { 60, 170, 180 } },
	summit_camp = { paper = { 214, 220, 232 }, rim = { 138, 152, 178 }, ink = { black = { 24, 32, 52 }, red = { 122, 14, 24 } }, edge = { 84, 96, 120 }, accent = { 190, 64, 44 }, shape = "peak", double = true, thick = 2, select = { 120, 140, 176 } },
	dune_market = { paper = { 250, 214, 150 }, rim = { 210, 140, 70 }, ink = { black = { 74, 36, 12 }, red = { 122, 14, 24 } }, edge = { 184, 92, 36 }, accent = { 110, 54, 28 }, shape = "sun", double = true, thick = 2, select = { 224, 140, 60 } },
	marsh_lanterns = { paper = { 214, 236, 150 }, rim = { 150, 176, 60 }, ink = { black = { 36, 52, 10 }, red = { 122, 14, 24 } }, edge = { 88, 120, 24 }, accent = { 236, 190, 36 }, shape = "lantern", double = true, thick = 2, select = { 170, 196, 60 } },
	snowy_hearth = { paper = { 244, 248, 255 }, rim = { 196, 214, 240 }, ink = { black = { 20, 32, 70 }, red = { 122, 14, 24 } }, edge = { 188, 44, 48 }, accent = { 56, 104, 168 }, shape = "flame", double = false, thick = 3, select = { 196, 60, 60 } },
	harbor_lights = { paper = { 198, 222, 248 }, rim = { 116, 158, 216 }, ink = { black = { 8, 28, 76 }, red = { 122, 14, 24 } }, edge = { 26, 64, 136 }, accent = { 236, 172, 48 }, shape = "buoy", double = false, thick = 3, select = { 60, 110, 200 } },
	tavern_feast = { paper = { 250, 200, 184 }, rim = { 206, 110, 96 }, ink = { black = { 66, 16, 16 }, red = { 100, 8, 18 } }, edge = { 146, 36, 38 }, accent = { 204, 144, 48 }, shape = "goblet", double = false, thick = 3, select = { 200, 80, 70 } },
	harvest_table = { paper = { 248, 216, 120 }, rim = { 214, 158, 50 }, ink = { black = { 60, 36, 6 }, red = { 122, 14, 24 } }, edge = { 146, 90, 18 }, accent = { 118, 148, 36 }, shape = "wheat", double = true, thick = 2, select = { 214, 150, 40 } },
	winter_table = { paper = { 206, 236, 248 }, rim = { 120, 186, 222 }, ink = { black = { 10, 36, 84 }, red = { 112, 12, 24 } }, edge = { 30, 104, 168 }, accent = { 190, 226, 255 }, shape = "crystal", double = true, thick = 2, select = { 110, 190, 240 } },
}

M.SHAPES = { "snow", "crystal", "flame", "flag", "moon", "star", "leaf", "wave", "peak", "sun", "lantern", "buoy", "goblet", "wheat" }

M.ORDER = {
	"winter_evening", "festival_night", "closing_time", "golden_gala", "meadow_picnic", "riverside_evening", "summit_camp",
	"dune_market", "marsh_lanterns", "snowy_hearth", "harbor_lights", "tavern_feast", "harvest_table", "winter_table",
}

local FIGURE = { A = true, K = true, Q = true, J = true }

function M.of(setId)
	if type(setId) ~= "string" then return nil end
	return M.THEMES[setId]
end

function M.ids()
	local out = {}
	for i, id in ipairs(M.ORDER) do out[i] = id end
	return out
end

function M.ornamentScale(rank)
	return FIGURE[tostring(rank)] and 1.2 or 1
end

local function lin(c)
	c = c / 255
	if c <= 0.03928 then return c / 12.92 end
	return ((c + 0.055) / 1.055) ^ 2.4
end
local function lum(c)
	return 0.2126 * lin(c[1]) + 0.7152 * lin(c[2]) + 0.0722 * lin(c[3])
end
function M.ratio(a, b)
	local x, y = lum(a), lum(b)
	if x < y then x, y = y, x end
	return (x + 0.05) / (y + 0.05)
end

local function times(c, t)
	return { math.floor(c[1] * t[1] / 255), math.floor(c[2] * t[2] / 255), math.floor(c[3] * t[3] / 255) }
end

-- The LIVE face (Client/CardFace): an opaque Frame filled with the set's paper colour (no picture multiplied into it, so the colour is
-- exactly the theme's), one vertical Color-only gradient fading to the rim colour over the outer FADE of the card height. Everything
-- the tests and the client need about that fill comes from here.
M.FADE = 0.18
M.INDEX_Y = 0.055 -- the corner index rows start this far down the card (CardFaceArt.IVORY_LAYOUT.rank.y), the worst place for ink on the rim fade

function M.drawnPaper(theme) return { theme.paper[1], theme.paper[2], theme.paper[3] } end

local function mixc(a, b, t)
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- the face colour at card height y (0 top .. 1 bottom), as the gradient draws it
function M.shadeAt(theme, y)
	local d = math.min(y, 1 - y)
	if d >= M.FADE then return { theme.paper[1], theme.paper[2], theme.paper[3] } end
	return mixc(theme.rim, theme.paper, math.max(0, d) / M.FADE)
end

function M.stops(theme)
	return { { 0, theme.rim }, { M.FADE, theme.paper }, { 1 - M.FADE, theme.paper }, { 1, theme.rim } }
end

function M.faceFill(setId)
	local theme = M.of(setId)
	if not theme then return nil end
	return { transparency = 0, paper = theme.paper, rim = theme.rim, stops = M.stops(theme), fade = M.FADE, ink = theme.ink }
end

function M.contrast(theme)
	local paper = M.drawnPaper(theme)
	local at = M.shadeAt(theme, M.INDEX_Y)
	return {
		red = M.ratio(theme.ink.red, paper), black = M.ratio(theme.ink.black, paper),
		redMid = M.ratio(theme.ink.red, at), blackMid = M.ratio(theme.ink.black, at),
	}
end

function M.faceContrast(setId)
	local theme = M.of(setId)
	if not theme then return nil end
	local c = M.contrast(theme)
	return { red = c.red, black = c.black, redIndex = c.redMid, blackIndex = c.blackMid, worst = math.min(c.red, c.black, c.redMid, c.blackMid) }
end

function M.passes(theme)
	local c = M.contrast(theme)
	local lo = M.MIN_CONTRAST
	return c.red >= lo and c.black >= lo and c.redMid >= lo and c.blackMid >= lo
end

function M.paperOf(setId)
	local theme = M.of(setId)
	if not theme then return { M.IVORY[1], M.IVORY[2], M.IVORY[3] } end
	return times(theme.paper, M.ART)
end

-- The hero fan ivory card look with this set's paper, edge and accent (a copy; no theme returns the look unchanged)
function M.heroLook(look, setId)
	local theme = M.of(setId)
	if not theme or type(look) ~= "table" then return look end
	local out = {}
	for k, v in pairs(look) do out[k] = v end
	out.paper = M.paperOf(setId)
	out.ink = { red = theme.ink.red, black = theme.ink.black }
	out.edge = theme.edge
	out.accent = theme.accent
	out.shape = theme.shape
	return out
end

return M
