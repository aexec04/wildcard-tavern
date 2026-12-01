--[[
	Shared/Engine/ScoreSnap.lua
	The "juice" numbers for playing and scoring a hand, pure and tested. Presentation only: nothing here touches a score, a
	Patron or the server. Client/ScoreSnapFX draws them. Calm mode and Reduce motion pass calm = true and every plan that moves
	something is nil (the client then sets the end value at once and creates no tween).

	TABLE            the numbers (tuned to the reference game's feel)
	cadence(n, fast, skipped)   seconds one scoring card or extra holds before the next: 0.45 s (Engine/GameSpeed beat), 0.3 s on Fast Forward, half when a tap skips
	total(n, fast, skipped)     seconds n entries take together
	popPlan(calm)               scoring card pop { peak 1.2, up, settle, wiggle 4 deg } (0.18 s in all), nil in Calm mode
	floatText(kind, amount)     "+11", "+4 Mult", "x1.5", "+3 Tips": the label that floats up from the source
	bumpPlan(kind, amount, calm) Chips / Mult box bump { peak, up, settle, flash }, nil in Calm mode; Mult bumps harder than Chips, xmult hardest
	punchPlan(amount, calm)     xmult punch { shake px 2 to 4, dur 0.15, ring, sparks }, nil in Calm mode or under x1.5
	countSteps(from, to, n)     the numbers a box ticks through, last one is exactly `to`
	tierOf(score, remaining)    "normal" under half the remaining Target, "big" from half, "huge" from all of it
	finalPlan(score, remaining, calm, fast)  the total's slam: { tier, hold 0.4, peak 1.4+, stroke, flash, shake, parts (huge only, <= MAX_PARTS) }
	TABLE.select / TABLE.hover   lift and scale of a picked or hovered hand card
]]

local GameSpeed = require(script.Parent.GameSpeed)

local M = {}

M.TABLE = {
	skipFactor = 0.5, -- the cadence is GameSpeed.BASE.beat; Fast Forward divides it by GameSpeed.FAST_FACTOR
	pop = { peak = 1.2, up = 0.09, settle = 0.09, wiggle = 4 },
	float = { rise = 40, dur = 0.5, size = 26 },
	bump = {
		chips = { peak = 1.15, up = 0.05, settle = 0.12, flash = false },
		mult = { peak = 1.3, up = 0.05, settle = 0.14, flash = true },
		xmult = { peak = 1.5, up = 0.06, settle = 0.2, flash = true },
		tips = { peak = 1.1, up = 0.05, settle = 0.1, flash = false },
	},
	punch = { minAmount = 1.5, shakeMin = 2, shakeMax = 4, shakeDur = 0.15, ring = 0.3, sparks = 8 },
	final = {
		hold = 0.4, from = 1.4, settle = 0.3, stepDur = 0.06, steps = 12,
		normal = { peak = 1.4, stroke = 3, flash = 0.5, shake = 3, shakeDur = 0.2, parts = 0 },
		big = { peak = 1.55, stroke = 4, flash = 0.7, shake = 6, shakeDur = 0.25, parts = 0 },
		huge = { peak = 1.75, stroke = 5, flash = 1.0, shake = 10, shakeDur = 0.32, parts = 24 },
		bigAt = 0.5, hugeAt = 1.0,
	},
	select = { px = 24, scale = 1.08, dur = 0.3, style = "Elastic" },
	hover = { px = 12, scale = 1.05, dur = 0.15, style = "Quad" },
	discard = { stagger = 0.04, dur = 0.4 },
}
M.MAX_PARTS = 24 -- live confetti and spark parts at once (one pool, reused)

local function clamp(x, lo, hi) return math.max(lo, math.min(hi, x)) end

function M.cadence(n, fast, skipped)
	local T = M.TABLE
	n = math.max(1, math.floor(tonumber(n) or 1))
	local c = GameSpeed.dur(GameSpeed.BASE.beat, fast)
	if skipped then c = c * T.skipFactor end
	return c
end

function M.total(n, fast, skipped)
	n = math.max(0, math.floor(tonumber(n) or 0))
	if n == 0 then return 0 end
	return M.cadence(n, fast, skipped) * n
end

function M.popPlan(calm)
	if calm then return nil end
	local p = M.TABLE.pop
	return { peak = p.peak, up = p.up, settle = p.settle, wiggle = p.wiggle, total = p.up + p.settle }
end

local function whole(x) return math.floor((tonumber(x) or 0) + 0.5) end

local function trim(x)
	local s = string.format("%.2f", x)
	s = s:gsub("0+$", "")
	s = s:gsub("%.$", "")
	return s
end

function M.floatText(kind, amount)
	amount = tonumber(amount) or 0
	if kind == "xmult" then return "x" .. trim(amount) end
	local sign = amount < 0 and "-" or "+"
	local n = math.abs(whole(amount))
	if kind == "mult" then return sign .. n .. " Mult" end
	if kind == "tips" then return sign .. n .. " Tips" end
	return sign .. n
end

function M.bumpPlan(kind, amount, calm)
	if calm then return nil end
	local b = M.TABLE.bump[kind] or M.TABLE.bump.chips
	local peak = b.peak
	if kind == "xmult" then peak = clamp(1.3 + 0.1 * ((tonumber(amount) or 1) - 1), 1.3, 1.6) end
	return { peak = peak, up = b.up, settle = b.settle, flash = b.flash }
end

function M.punchPlan(amount, calm)
	if calm then return nil end
	amount = tonumber(amount) or 1
	local p = M.TABLE.punch
	if amount < p.minAmount then return nil end
	local px = clamp(p.shakeMin + (amount - p.minAmount) * 2, p.shakeMin, p.shakeMax)
	return { shake = px, shakeDur = p.shakeDur, ring = p.ring, sparks = p.sparks }
end

function M.countSteps(from, to, n)
	from, to = whole(from), whole(to)
	n = math.max(1, math.floor(tonumber(n) or 1))
	local out = {}
	if from == to then out[1] = to; return out end
	n = math.min(n, math.abs(to - from))
	for i = 1, n do out[i] = whole(from + (to - from) * i / n) end
	out[n] = to
	return out
end

function M.tierOf(score, remaining)
	score = tonumber(score) or 0
	remaining = tonumber(remaining)
	if not remaining or remaining <= 0 then return "normal" end -- no Target left to beat (already cleared, or unknown): a plain landing
	local share = score / remaining
	local F = M.TABLE.final
	if share >= F.hugeAt then return "huge" end
	if share >= F.bigAt then return "big" end
	return "normal"
end

function M.finalPlan(score, remaining, calm, fast)
	local F = M.TABLE.final
	local tier = M.tierOf(score, remaining)
	if calm then return { tier = tier, hold = 0, calm = true, stepDur = 0, steps = 1, parts = 0 } end
	local t = F[tier]
	local k = 1 / GameSpeed.factor(fast)
	return {
		tier = tier, hold = F.hold * k, from = F.from, peak = t.peak, settle = F.settle * k, stroke = t.stroke, flash = t.flash,
		shake = t.shake, shakeDur = t.shakeDur, parts = math.min(t.parts, M.MAX_PARTS), stepDur = F.stepDur * k, steps = F.steps,
	}
end

return M
