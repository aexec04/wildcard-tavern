--[[
	Engine/PopMotion.lua
	One motion style for every popup and page (Client/VisualHelpers popIn and popOut): the backdrop fades and the panel slides up a few pixels
	while it settles from a slightly smaller size, all in 0.12 s (through Engine/GameSpeed, so Fast Forward shortens it). A full screen page
	only fades (its layout measures the panel, so it never moves or scales). A tab switch (another page opening while one is open) and Calm
	mode are static: no fade, no slide, no scale, the page is simply there on the frame of the click. Nothing ever starts from nothing: the
	fade starts at 60 percent of the backdrop's own opacity and the scale at 0.95. Pure numbers, no Roblox calls.
]]
local GameSpeed = require(script.Parent.GameSpeed)
local M = {}

M.DURATION = 0.12
M.SLIDE_PX = 12
M.FROM_SCALE = 0.95
M.OUT_SCALE = 0.95
M.FROM_OPACITY = 0.6 -- the backdrop starts at this share of the opacity it settles at (never fully transparent)

-- The transparency a backdrop fades in FROM, given the transparency it settles at: 60 percent of its own opacity, never 1.
function M.startTransparency(target)
	target = math.clamp(tonumber(target) or 0, 0, 1)
	return 1 - (1 - target) * M.FROM_OPACITY
end

-- calm: Calm mode on. fullScreen: a full screen page. fast: Fast Forward is on. switching: a page opens while another closes (a tab click).
-- Returns what to tween on the way in (`in`) and out (`out`).
function M.plan(calm, fullScreen, fast, switching)
	if calm or switching then
		return { animate = false, duration = 0, slide = 0, fromScale = 1, outScale = 1, fade = false }
	end
	return {
		animate = true,
		duration = GameSpeed.dur(M.DURATION, fast == true, false),
		slide = fullScreen and 0 or M.SLIDE_PX,
		fromScale = fullScreen and 1 or M.FROM_SCALE,
		outScale = fullScreen and 1 or M.OUT_SCALE,
		fade = true,
	}
end

-- How long a page takes to leave. A page or popup that closes because another one is opening (a tab switch) leaves at once, on the same
-- frame the new one appears, so only one is ever on screen and nothing fades over the new page; every other close keeps the plan's fade.
M.INSTANT = 0.01
function M.outDuration(plan, fullScreen, switching)
	if not plan.animate or switching then return M.INSTANT end
	return plan.duration
end

return M
