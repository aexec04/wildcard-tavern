--[[
	Shared/Engine/ButtonLiftRules.lua
	Pure rules (tested) for how a painted button lifts, shared by every painted gameplay button (Client/ButtonLift applies them).

	plan(hover, pressed, focused, calm, fast) -> { scale, lift, glow, glowT, raise, seconds }
	  hover / focus  scale 1.06 and rise 3 px, the silhouette glow shows (ImageTransparency GLOW_T)
	  pressed        dips to 0.96, no rise
	  rest           scale 1, no rise, glow hidden
	  seconds        0.08 through Engine/GameSpeed (Fast Forward divides it); 0 in Calm mode (Reduce motion): the
	                 change is instant, no tween, and the glow and tint still show
	  raise          1 while lit: the button's ZIndex goes up by 1 so it stays above its neighbours
	The glow is a second copy of the button's own painted picture (same image, slice and crop) drawn just behind it and
	GLOW_SCALE larger, so it shows as a warm rim that follows the real silhouette. Never a plain rectangle.
]]

local GameSpeed = require(script.Parent.GameSpeed)

local R = {}

R.HOVER_SCALE = 1.06
R.PRESS_SCALE = 0.96
R.LIFT_PX = 3
R.SECONDS = 0.08
R.GLOW_SCALE = 1.1 -- drawn behind the frame: a rim a few pixels wide around the exact shape
R.GLOW_T = 0.35
R.GLOW_COLOR = { 255, 214, 120 }

function R.plan(hover, pressed, focused, calm, fast)
	local lit = hover == true or focused == true or pressed == true
	local scale, lift = 1, 0
	if pressed then
		scale = R.PRESS_SCALE
	elseif hover or focused then
		scale, lift = R.HOVER_SCALE, R.LIFT_PX
	end
	return {
		scale = scale,
		lift = lift,
		glow = lit,
		glowT = lit and R.GLOW_T or 1,
		raise = lit and 1 or 0,
		seconds = calm and 0 or GameSpeed.dur(R.SECONDS, fast == true, false),
	}
end

return R
