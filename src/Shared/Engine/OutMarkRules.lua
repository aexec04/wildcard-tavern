--[[
	Shared/Engine/OutMarkRules.lua
	When the "No score" marks (Client/CardOutMark) may exist at all: only on the live table, while a round is being played.
	Round Select, the Shop, the Tavern Map, the Run Over screen and any other phase never carry a mark, even though the next
	round's hand is already dealt (and hidden) behind them.

	live(state)   -> boolean   true only when state.phase == "playing" and the round is not over
]]

local OutMarkRules = {}

function OutMarkRules.live(state)
	if type(state) ~= "table" then return false end
	if state.phase ~= "playing" then return false end
	if state.roundOver then return false end
	return true
end

return OutMarkRules
