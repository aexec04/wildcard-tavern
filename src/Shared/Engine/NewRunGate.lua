--[[
	Engine/NewRunGate.lua
	When the main menu shows its "New Run..." button. A fresh player only sees Deal Me In; New Run appears once they have played a hand
	(profile stats from the server state: handsPlayedTotal).
]]
local NewRunGate = {}

function NewRunGate.show(stats)
	if type(stats) ~= "table" then return false end
	local hands = tonumber(stats.handsPlayedTotal) or 0
	return hands >= 1
end

return NewRunGate
