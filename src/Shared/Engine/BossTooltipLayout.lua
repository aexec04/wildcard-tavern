--[[
	Shared/Engine/BossTooltipLayout.lua
	Pure layout and rules for the Boss portrait tooltip on the play table (display only, tested). The portrait at the right end of the
	red health bar is THE persistent place the boss rule is read on the table: hover it (mouse) or tap it (touch) and a plate opens just
	under it with the boss name, the rule in plain words and the "Beat it" reward. Client/BossCardFX draws it from these numbers.

	BossTooltipLayout.lines(name, rule, tips, banned) -> { name, rule, reward|nil }
	BossTooltipLayout.hitRect(portrait, w, h)         -> rect, the invisible tap target: at least 44 px, centred on the portrait, on screen
	BossTooltipLayout.rect(portrait, w, h, lines)     -> { x, y, w, h, side, name, rule, reward } plate rect in table pixels (name/rule/reward are
	                                                     plate-local label rects), fully on screen, just below the hit target (above it when
	                                                     there is no room below)
	BossTooltipLayout.badge(portrait)                 -> portrait-local rect of the tiny "i" badge in the top right corner
	BossTooltipLayout.visible(hover, pinned)          -> true when the plate shows (mouse hover, or a touch tap left it pinned open)
	BossTooltipLayout.tap(pinned, lastInputIsTouch)   -> the new pinned flag after a tap on the portrait (a mouse click never pins: hover owns it)
	BossTooltipLayout.fade(calm, fast)                -> seconds of the fade (0.1 s through Engine/GameSpeed, 0 in Calm and Reduce motion)
	BossTooltipLayout.Z / DISMISS_Z / HIT_Z           -> z order: above the table and the cards, below every popup
]]

local BossRuleFit = require(script.Parent.BossRuleFit)
local Moments = require(script.Parent.Gameplay2Moments)
local GameSpeed = require(script.Parent.GameSpeed)

local M = {}

M.HIT_MIN = 44
M.MAX_W = 300
M.EDGE = 4 -- the plate never comes closer than this to a screen edge
M.GAP = 6 -- between the hit target and the plate
M.PAD = 10
M.ROW_GAP = 4
M.NAME_SIZE, M.RULE_SIZE, M.REWARD_SIZE = 18, 15, 15
M.DISMISS_Z, M.Z, M.HIT_Z = 48, 50, 52 -- the table's cards are under 40, the popups' backdrops are separate layers above
M.LINE_FACTOR = 1.2
M.WIDE = 1.12 -- the word-wrap estimate runs 12 percent wide, so the real text never needs another line than the plate holds

function M.lines(name, rule, tips, banned)
	local r = tostring(rule or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
	local reward = (not banned) and Moments.bossRewardLine(tips) or nil
	return { name = tostring(name or "Boss"), rule = r, reward = reward }
end

function M.hitRect(portrait, w, h)
	local side = math.max(M.HIT_MIN, math.floor(portrait.w), math.floor(portrait.h))
	side = math.min(side, math.floor(w), math.floor(h))
	local x = math.floor(portrait.x + portrait.w / 2 - side / 2 + 0.5)
	local y = math.floor(portrait.y + portrait.h / 2 - side / 2 + 0.5)
	x = math.max(0, math.min(w - side, x))
	y = math.max(0, math.min(h - side, y))
	return { x = x, y = y, w = side, h = side }
end

local function rowH(size) return math.ceil(size * M.LINE_FACTOR) end

function M.rect(portrait, w, h, lines)
	local hit = M.hitRect(portrait, w, h)
	local tw = math.max(60, math.min(M.MAX_W, w - 2 * M.EDGE))
	local inner = tw - 2 * M.PAD
	local ruleLines = lines.rule ~= "" and BossRuleFit.lines(lines.rule, M.RULE_SIZE * M.WIDE, inner) or 0
	local rewardLines = lines.reward and BossRuleFit.lines(lines.reward, M.REWARD_SIZE * M.WIDE, inner) or 0
	local y = M.PAD
	local nameR = { x = M.PAD, y = y, w = inner, h = rowH(M.NAME_SIZE) } -- one line, cut with dots when the name is long
	y = y + nameR.h
	local ruleR, rewardR
	if ruleLines > 0 then
		y = y + M.ROW_GAP
		ruleR = { x = M.PAD, y = y, w = inner, h = ruleLines * rowH(M.RULE_SIZE) }
		y = y + ruleR.h
	end
	if rewardLines > 0 then
		y = y + M.ROW_GAP
		rewardR = { x = M.PAD, y = y, w = inner, h = rewardLines * rowH(M.REWARD_SIZE) }
		y = y + rewardR.h
	end
	local th = y + M.PAD
	local x = math.floor(hit.x + hit.w - tw) -- right edges line up: the portrait sits at the right end of the bar
	x = math.max(M.EDGE, math.min(w - tw - M.EDGE, x))
	local py, side = hit.y + hit.h + M.GAP, "below"
	if py + th > h - M.EDGE then
		local above = hit.y - M.GAP - th
		if above >= M.EDGE then py, side = above, "above" end
	end
	py = math.max(M.EDGE, math.min(h - M.EDGE - th, py))
	return { x = x, y = py, w = tw, h = th, side = side, name = nameR, rule = ruleR, reward = rewardR }
end

function M.badge(portrait)
	local s = math.max(14, math.min(18, math.floor(portrait.w * 0.3)))
	return { x = math.floor(portrait.w - s - 2), y = 2, w = s, h = s }
end

function M.visible(hover, pinned) return hover == true or pinned == true end

function M.tap(pinned, lastInputIsTouch)
	if lastInputIsTouch ~= true then return false end
	return not pinned
end

function M.fade(calm, fast) return GameSpeed.timing("tipFade", fast == true, calm == true) end

return M
