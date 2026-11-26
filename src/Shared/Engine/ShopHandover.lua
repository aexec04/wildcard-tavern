--[[
	Shared/Engine/ShopHandover.lua
	Marlo hands over what you buy at the Counter. Pure (tested); Client/ShopScene draws it.

	  ShopHandover.DURATION           0.35 s: the bought card slides from its shelf spot toward its owner
	  ShopHandover.EVENT              the ShopkeeperLines event Marlo says ("Here you go!")
	  ShopHandover.pick(slots, x, y)  the slot rect ({ x, y, w, h }) that holds the point, or nil
	  ShopHandover.plan(kind, calm, fast, from, frame)
	      -> nil in Calm mode and on Fast speed (the card is simply sold: no ghost, no motion), else
	         { duration, from = rect, to = rect, fade = seconds the card fades at the end }
	  kind: "patron" (and a House Pass) slides left to the Patron seats; "pack" slides down to the player.
	  from: the slot's rect in the shop frame's pixels; frame: { w, h } of the shop frame.
]]

local ShopHandover = {}

ShopHandover.DURATION = 0.35
ShopHandover.EVENT = "handOver"
ShopHandover.END_SCALE = 0.4 -- the card is this share of its size when it arrives

function ShopHandover.pick(slots, x, y)
	for _, s in ipairs(slots or {}) do
		if x >= s.x and x <= s.x + s.w and y >= s.y and y <= s.y + s.h then return s end
	end
	return nil
end

function ShopHandover.plan(kind, calm, fast, from, frame)
	if calm or fast or not from or not frame then return nil end
	local w, h = from.w * ShopHandover.END_SCALE, from.h * ShopHandover.END_SCALE
	local cx, cy
	if kind == "pack" then
		cx, cy = from.x + from.w / 2, frame.h + h -- down off the shelf, toward the player
	else
		cx, cy = -w, math.min(math.max(from.y + from.h / 2, 80), 200) -- left, toward the Patron seats beside the Counter
	end
	return {
		duration = ShopHandover.DURATION,
		from = { x = from.x, y = from.y, w = from.w, h = from.h },
		to = { x = cx - w / 2, y = cy - h / 2, w = w, h = h },
		fade = 0.12,
	}
end

return ShopHandover
