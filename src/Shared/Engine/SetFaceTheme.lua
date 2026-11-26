--[[
	Shared/Engine/SetFaceTheme.lua
	Per Card Set card FACE theme, pure and tested. Every set draws the same readable painted ivory face (ConceptTCardFaces:
	large rank and suit, calm centre) and expresses its theme with code only:
	  tint     colour multiplied over the painted face (a light tint of the paper, never a pattern)
	  edge     colour of the themed border drawn just inside the painted border
	  accent   colour of the two corner ornaments (top-right and bottom-left, the corners the index leaves free)
	  shape    ornament shape: diamond, ring, dot, bar, square (suit shapes stay in the picture, colour is never the only cue)
	  double   a second thin border inside the first
	  thick    border thickness in pixels
	Court cards and Aces draw their ornaments larger (the small themed motif).
	The default set (Classic Tavern) has no theme: M.of returns nil and the clean classic face is drawn untouched.

	M.of(setId)             -> theme table or nil (nil for the default, an unknown id or nil)
	M.ids()                 -> list of themed set ids
	M.tintColor(theme)      -> { r, g, b } tint
	M.contrast(theme)       -> { red = ratio, black = ratio } of the measured painted ink on the tinted painted paper
	M.passes(theme)         -> true when both ratios reach M.MIN_CONTRAST
	M.paperOf(setId)        -> { r, g, b } the tinted ivory (flat previews), the plain ivory when unthemed
	M.heroLook(look, setId) -> the CardSetsRoom ivory card look with this theme's paper, edge and accent
	M.ornamentScale(rank)   -> 1 for number cards, 1.4 for A, K, Q and J
]]

local M = {}

M.MIN_CONTRAST = 4.5
-- measured from art-wip/concept_t_faces (paper median, red pip mean, black index mean)
M.PAPER = { 232, 200, 145 }
M.RED = { 162, 30, 11 }
M.BLACK = { 23, 16, 7 }
M.IVORY = { 246, 236, 214 }

M.THEMES = {
	winter_evening = { tint = { 165, 208, 255 }, edge = { 62, 120, 190 }, accent = { 150, 200, 240 }, shape = "ring", double = true, thick = 2 },
	festival_night = { tint = { 255, 246, 232 }, edge = { 205, 90, 30 }, accent = { 200, 40, 70 }, shape = "diamond", double = false, thick = 3 },
	closing_time = { tint = { 253, 246, 238 }, edge = { 96, 60, 34 }, accent = { 160, 112, 62 }, shape = "bar", double = false, thick = 3 },
	golden_gala = { tint = { 255, 246, 214 }, edge = { 170, 120, 14 }, accent = { 224, 176, 40 }, shape = "diamond", double = true, thick = 2 },
	meadow_picnic = { tint = { 196, 241, 175 }, edge = { 58, 128, 52 }, accent = { 226, 104, 130 }, shape = "dot", double = false, thick = 3 },
	riverside_evening = { tint = { 168, 234, 234 }, edge = { 24, 112, 124 }, accent = { 120, 84, 170 }, shape = "ring", double = false, thick = 3 },
	summit_camp = { tint = { 231, 235, 243 }, edge = { 84, 96, 120 }, accent = { 190, 64, 44 }, shape = "square", double = true, thick = 2 },
	dune_market = { tint = { 255, 246, 238 }, edge = { 184, 92, 36 }, accent = { 110, 54, 28 }, shape = "bar", double = true, thick = 2 },
	marsh_lanterns = { tint = { 216, 238, 154 }, edge = { 88, 120, 24 }, accent = { 236, 190, 36 }, shape = "dot", double = true, thick = 2 },
	snowy_hearth = { tint = { 225, 235, 255 }, edge = { 188, 44, 48 }, accent = { 56, 104, 168 }, shape = "ring", double = false, thick = 3 },
	harbor_lights = { tint = { 210, 226, 248 }, edge = { 26, 64, 136 }, accent = { 236, 172, 48 }, shape = "square", double = false, thick = 3 },
	tavern_feast = { tint = { 255, 246, 244 }, edge = { 146, 36, 38 }, accent = { 204, 144, 48 }, shape = "diamond", double = false, thick = 3 },
	harvest_table = { tint = { 255, 246, 222 }, edge = { 146, 90, 18 }, accent = { 118, 148, 36 }, shape = "dot", double = true, thick = 2 },
	winter_table = { tint = { 246, 242, 254 }, edge = { 96, 76, 166 }, accent = { 150, 184, 238 }, shape = "diamond", double = true, thick = 2 },
}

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

function M.tintColor(theme)
	return theme and theme.tint or { 255, 255, 255 }
end

function M.ornamentScale(rank)
	return FIGURE[tostring(rank)] and 1.4 or 1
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

function M.contrast(theme)
	local t = M.tintColor(theme)
	local paper = times(M.PAPER, t)
	return { red = M.ratio(times(M.RED, t), paper), black = M.ratio(times(M.BLACK, t), paper) }
end

function M.passes(theme)
	local c = M.contrast(theme)
	return c.red >= M.MIN_CONTRAST and c.black >= M.MIN_CONTRAST
end

function M.paperOf(setId)
	local theme = M.of(setId)
	if not theme then return { M.IVORY[1], M.IVORY[2], M.IVORY[3] } end
	return times(M.IVORY, theme.tint)
end

-- The hero fan ivory card look with this set's paper, edge and accent (a copy; no theme returns the look unchanged)
function M.heroLook(look, setId)
	local theme = M.of(setId)
	if not theme or type(look) ~= "table" then return look end
	local out = {}
	for k, v in pairs(look) do out[k] = v end
	out.paper = M.paperOf(setId)
	out.edge = theme.edge
	out.accent = theme.accent
	out.shape = theme.shape
	return out
end

return M
