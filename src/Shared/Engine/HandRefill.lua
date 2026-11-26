--[[
	Engine/HandRefill.lua
	Rules for the hand row after a Play Hand or a Discard (pure numbers, unit tested; the client only applies them):

	  * an empty slot draws nothing: a hand slot that holds no visible card has no outline, no fill, no stroke and no
	    contact shadow, but keeps its size so the row does not jump (slotDraws, emptyLook);
	  * replacement cards arrive fast: 0.04 s apart, 0.25 s each, so a full hand of 8 is in place by 0.53 s, well inside
	    the 0.8 s budget; Calm mode (Reduce Motion / Reduce Shake) has no tweens, every card is in place at once (schedule);
	  * the score tally never holds the hand back: the unplayed and the new cards stay on screen while the tally plays,
	    and are only stepped aside when the played row reaches deep into the hand row (mustHideHand).

	  HandRefill.schedule(count, calm) -> { { delay, dur }, ... } per dealt card, 1-based
	  HandRefill.total(count, calm)    -> seconds until the last card has landed
]]

local HandRefill = {}

HandRefill.STAGGER = 0.04 -- seconds between replacement cards
HandRefill.DEAL_TIME = 0.25 -- seconds one replacement card travels
HandRefill.BUDGET = 0.8 -- Play Hand press to a full new hand, at most (the server reply comes on top of nothing: it is not a fixed wait)
HandRefill.OVERLAP_OK = 24 -- px the played row may reach into the hand row before the hand steps aside

function HandRefill.schedule(count, calm)
	local out = {}
	for i = 1, math.max(0, math.floor(tonumber(count) or 0)) do
		if calm then
			out[i] = { delay = 0, dur = 0 }
		else
			out[i] = { delay = (i - 1) * HandRefill.STAGGER, dur = HandRefill.DEAL_TIME }
		end
	end
	return out
end

function HandRefill.total(count, calm)
	local last = HandRefill.schedule(count, calm)
	last = last[#last]
	return last and (last.delay + last.dur) or 0
end

-- a slot draws only while it holds a card the player can see
function HandRefill.slotDraws(hasCard, cardVisible)
	return hasCard == true and cardVisible == true
end

-- what an empty slot looks like: nothing at all
function HandRefill.emptyLook()
	return { backgroundTransparency = 1, strokes = false, shadow = false }
end

-- the played row stands over the hand row only this much: the hand stays up; deeper than that it steps aside while scoring
function HandRefill.mustHideHand(bandBottom, handTop)
	if type(bandBottom) ~= "number" or type(handTop) ~= "number" then return true end
	return bandBottom > handTop + HandRefill.OVERLAP_OK
end

-- an outline (a pick ring, a card copy's edge) is only ever drawn while its own card is, and never over a modal
function HandRefill.outlineShows(cardVisible, modalOpen)
	return cardVisible == true and modalOpen ~= true
end

return HandRefill
