--[[
	BossRuleIcons.lua
	One icon slot per boss rule, keyed by BossRounds id, for the rule chip, the Boss card emblem and the boss intro plate.
	Pure Lua, no Roblox APIs, static (Calm mode and Reduce motion need nothing).

	BossRuleIcons.CATEGORY                 the ContentArt map that holds painted 128 px icons ("boss_rule_icons", Engine/BossRuleIconArt)
	BossRuleIcons.artId(ContentArt, id)    painted asset id or nil
	BossRuleIcons.shapes(id)               vector badge shapes (never nil for a known id): the hand drawn glyph for the three Nights 7 to 12 rules,
	                                       else a badge for the rule family (BossRounds rules tag), in the set colours
	BossRuleIcons.resolve(ContentArt, id)  { kind = "art", id = ... } or { kind = "shapes", shapes = ... } or nil for an unknown id
	BossRuleIcons.line(id)                 the one kind line (60 characters or less) for the rule
	BossRuleIcons.edgeOf(setId)            the badge outline colour for a Card Set (its plate edge)
	BossRuleIcons.lineStyle(setId)         { plate, ink } the line is drawn in (the set's hint plate, 7:1)
	BossRuleIcons.LINE_SIZE                16
	BossRuleIcons.lineRect(w, h, line, iconSide)  -> { icon = rect, text = rect, lines } layout of badge plus line on one plate that fits w x h
]]

local Glyphs = require(script.Parent.BossRuleGlyphs)
local BossRounds = require(script.Parent.BossRounds)

local M = {}

M.CATEGORY = "boss_rule_icons"
M.LINE_SIZE = 16
M.LINE_MAX = 60
M.MIN_CONTRAST = 7
M.PLATE = Glyphs.PLATE

local CREAM = { 255, 244, 222 }
local CORAL = { 255, 150, 130 }
local GOLD = { 246, 206, 110 }

local function r(x, y, w, h, rot, color) return { kind = "rect", x = x, y = y, w = w, h = h, rot = rot, color = color } end
local function o(x, y, w, h, color) return { kind = "round", x = x, y = y, w = w, h = h, rot = 0, color = color } end
local SLASH = r(0.44, 0.04, 0.12, 0.92, 45, CORAL)

-- one badge per rule family tag (BossRounds BOSS_RULE_TAGS), shapes only
local FAMILY = {
	fewerHands = { r(0.16, 0.2, 0.34, 0.5, -14, CREAM), r(0.42, 0.2, 0.34, 0.5, 14, CREAM), r(0.2, 0.78, 0.6, 0.12, 0, CORAL) },
	fewerDiscards = { r(0.2, 0.3, 0.6, 0.58, 0, CREAM), r(0.14, 0.18, 0.72, 0.12, 0, CREAM), SLASH },
	lowHandSize = { r(0.28, 0.12, 0.44, 0.62, 0, CREAM), r(0.2, 0.8, 0.6, 0.12, 0, CORAL) },
	cardToss = { r(0.16, 0.34, 0.4, 0.5, 24, CREAM), o(0.6, 0.12, 0.2, 0.2, CORAL), o(0.74, 0.34, 0.14, 0.14, CORAL) },
	cardCount = { r(0.12, 0.2, 0.34, 0.5, 0, CREAM), r(0.34, 0.26, 0.34, 0.5, 0, GOLD), r(0.54, 0.32, 0.34, 0.5, 0, CREAM) },
	suitDebuff = { o(0.2, 0.2, 0.6, 0.6, CREAM), SLASH },
	faceDebuff = { o(0.34, 0.1, 0.32, 0.32, CREAM), r(0.2, 0.5, 0.6, 0.36, 0, CREAM), SLASH },
	oddRank = { o(0.1, 0.38, 0.24, 0.24, CREAM), o(0.66, 0.38, 0.24, 0.24, CREAM), o(0.38, 0.38, 0.24, 0.24, CORAL) },
	noRepeat = { o(0.1, 0.3, 0.4, 0.4, CREAM), o(0.5, 0.3, 0.4, 0.4, CREAM), SLASH },
	handBan = { r(0.2, 0.3, 0.6, 0.5, 0, CREAM), r(0.28, 0.1, 0.12, 0.26, 0, CREAM), r(0.5, 0.1, 0.12, 0.26, 0, CREAM), SLASH },
	targetBoost = { r(0.42, 0.28, 0.16, 0.62, 0, GOLD), r(0.26, 0.2, 0.3, 0.14, -40, GOLD), r(0.44, 0.2, 0.3, 0.14, 40, GOLD) },
	weakenChips = { o(0.14, 0.14, 0.5, 0.5, CREAM), r(0.62, 0.52, 0.14, 0.4, 0, CORAL), r(0.5, 0.74, 0.38, 0.12, 0, CORAL) },
	weakenMult = { r(0.2, 0.2, 0.6, 0.14, 0, CREAM), r(0.43, 0.04, 0.14, 0.44, 0, CREAM), r(0.62, 0.52, 0.14, 0.4, 0, CORAL), r(0.5, 0.74, 0.38, 0.12, 0, CORAL) },
	tipsDrain = { o(0.16, 0.16, 0.56, 0.56, GOLD), o(0.62, 0.62, 0.24, 0.24, CORAL), SLASH },
	patronLimit = { o(0.34, 0.1, 0.32, 0.32, CREAM), r(0.22, 0.48, 0.56, 0.3, 0, CREAM), r(0.16, 0.84, 0.68, 0.1, 0, CORAL) },
}
-- the clock hands need a colour that reads on the ice face, so the slow start badge draws them in cream over a coral ring
FAMILY.slowStart = { o(0.1, 0.1, 0.8, 0.8, CORAL), o(0.2, 0.2, 0.6, 0.6, CREAM), r(0.47, 0.26, 0.08, 0.28, 0, CORAL), r(0.47, 0.48, 0.24, 0.08, 0, CORAL) }
FAMILY.default = { r(0.44, 0.12, 0.12, 0.5, 0, CORAL), o(0.42, 0.72, 0.16, 0.16, CORAL) }

local function defOf(id) return type(id) == "string" and BossRounds.getById(id) or nil end

function M.artId(ContentArt, id)
	if type(id) ~= "string" or not ContentArt or not ContentArt.getImageId then return nil end
	local ok, v = pcall(ContentArt.getImageId, M.CATEGORY, id)
	return ok and v or nil
end

function M.shapes(id)
	local g = Glyphs.get(id)
	if g then return g.shapes end
	local def = defOf(id)
	if not def then return nil end
	return FAMILY[def.rules and def.rules[1] or ""] or FAMILY.default
end

function M.resolve(ContentArt, id)
	if not defOf(id) then return nil end
	local art = M.artId(ContentArt, id)
	if art then return { kind = "art", id = art } end
	return { kind = "shapes", shapes = M.shapes(id) }
end

function M.line(id)
	local def = defOf(id)
	if not def then return "" end
	local t = tostring(def.description or ""):gsub("%s+", " ")
	return t
end

function M.lineStyle(setId)
	local ok, CS = pcall(require, script.Parent.CosmeticSets)
	local s = ok and CS.hintStyleOf(setId) or nil
	if s then return { plate = s.plate, ink = s.ink } end
	return { plate = { 30, 22, 18 }, ink = { 250, 240, 220 } }
end

function M.edgeOf(setId)
	local ok, CS = pcall(require, script.Parent.CosmeticSets)
	local s = ok and CS.hintStyleOf(setId) or nil
	return s and s.edge or { 246, 196, 70 }
end

-- Badge on the left, the line (16 px, wraps to as many lines as the width needs) on the right, all inside w x h.
-- charW is the average 16 px glyph width; the whole thing is one plate so the badge never covers a letter.
M.CHAR_W = 8.4
M.PAD = 8
M.GAP = 10
function M.lineRect(w, h, line, iconSide)
	local pad, gap = M.PAD, M.GAP
	local side = math.max(24, math.min(iconSide or 44, h - 2 * pad))
	local textW = math.max(40, w - 2 * pad - side - gap)
	local perLine = math.max(1, math.floor(textW / M.CHAR_W))
	local lines = math.max(1, math.ceil(#tostring(line) / perLine))
	local lineH = M.LINE_SIZE + 4
	local textH = lines * lineH
	local ph = math.max(side, textH) + 2 * pad
	return {
		plate = { x = 0, y = 0, w = w, h = ph },
		icon = { x = pad, y = math.floor((ph - side) / 2), w = side, h = side },
		text = { x = pad + side + gap, y = math.floor((ph - textH) / 2), w = textW, h = textH },
		lines = lines,
	}
end

-- Round Select Boss card name plate: the 44 px badge sits at the plate's left edge, the name centres in the rest (18 px bold, about 10.5 px a letter).
M.NAME_ICON = 44
M.NAME_PAD = 52
M.NAME_CHAR_W = 10.5
function M.nameRect(plateW, name)
	local textW = math.max(40, plateW - M.NAME_PAD)
	local perLine = math.max(1, math.floor(textW / M.NAME_CHAR_W))
	local lines = math.max(1, math.ceil(#tostring(name or "") / perLine))
	return { icon = { x = 2, w = M.NAME_ICON }, text = { x = M.NAME_PAD, w = textW }, lines = lines }
end

return M
