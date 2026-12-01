--[[
	Engine/HandClose.lua
	Pure numbers for closing the hand row the moment Play Hand is pressed (Client/HandClose draws it). The played cards fly off as
	copies in the flight layer, so their slots leave the row at once and the cards that stay slide together and re-fan, instead
	of standing around an empty slot until the server reply rebuilds the hand.

	HandClose.DURATION                    seconds the held cards take to settle (calm mode: none)
	HandClose.MAX_INSTANCES               most Instances one Play Hand may create (card copies, their faces, fx): see Tests
	HandClose.rowLefts(frameW, widths, gap)
	                                      left edge (frame pixels) of each slot in a centred horizontal list
	HandClose.plan(frameW, widths, gap, removed, calm)
	                                      removed: { [slotIndex] = true } for the played slots, widths in row order.
	                                      -> { keep = { slotIndex... } (row order), dx = { [slotIndex] = px the slot moves left (+) or
	                                      right (-) when the row closes }, fan = { [slotIndex] = { x, y, rot, scale } } the new fan
	                                      pose of each kept slot (Engine/PlayMotion, `count` = kept cards), gapFree = true }
	HandClose.ease(t)                     0..1 ease out (cubic)
]]

local PlayMotion = require(script.Parent.PlayMotion)

local M = {}

M.DURATION = 0.18
M.MAX_INSTANCES = 200 -- one 5 card play from an 8 card hand (Tests/HandCloseTests measures it)

function M.rowLefts(frameW, widths, gap)
	local total = 0
	for i, w in ipairs(widths) do total = total + w + (i > 1 and gap or 0) end
	local x = (frameW - total) / 2
	local out = {}
	for i, w in ipairs(widths) do
		out[i] = x
		x = x + w + gap
	end
	return out
end

function M.ease(t)
	if t <= 0 then return 0 end
	if t >= 1 then return 1 end
	local u = 1 - t
	return 1 - u * u * u
end

function M.plan(frameW, widths, gap, removed, calm)
	local before = M.rowLefts(frameW, widths, gap)
	local keepW, keep = {}, {}
	for i, w in ipairs(widths) do
		if not removed[i] then keep[#keep + 1] = i; keepW[#keepW + 1] = w end
	end
	local after = M.rowLefts(frameW, keepW, gap)
	local dx, fan = {}, {}
	local n = #keep
	for k, i in ipairs(keep) do
		dx[i] = calm and 0 or (before[i] - after[k])
		local fx, fy = PlayMotion.cardOffset(k, n)
		fan[i] = {
			x = math.floor(fx + 0.5), y = math.floor(fy + 0.5),
			rot = PlayMotion.cardTilt(k, n), scale = PlayMotion.cardScale(k, n),
		}
	end
	return { keep = keep, dx = dx, fan = fan, gapFree = true }
end

return M
