--[[
	Engine/PendingGate.lua
	One send per action while its request is pending. A double tap, a two finger tap, or a tap plus a key press that lands before the
	server answers must never fire the same remote twice (buy twice, pick two Patrons, skip and select at once). Each action has a key
	("reroll", "buy:<offerId>", "choice"); a key stays closed until release(key) (the server answered, the screen changed) or `timeout`
	seconds pass, so a request the server refused never leaves a button dead. An exclusive group closes together: gate:try(key, now, group)
	also refuses while any other key of the same group is pending (Select and Skip share "round").

	local gate = PendingGate.new(2.5)
	if gate:try("reroll", os.clock()) then  -- send  end
	gate:release("reroll")   gate:releaseGroup("round")   gate:releaseAll()
]]

local PendingGate = {}
PendingGate.__index = PendingGate

function PendingGate.new(timeout)
	return setmetatable({ timeout = timeout or 2.5, open = {} }, PendingGate)
end

function PendingGate:pending(key, now, group)
	for k, e in pairs(self.open) do
		if now - e.at < (e.timeout or self.timeout) and now >= e.at and (k == key or (group ~= nil and e.group == group)) then return true end
	end
	return false
end

-- true: send now (the key closes). false: this action, or another of its group, is already on its way.
function PendingGate:try(key, now, group, timeout)
	if self:pending(key, now, group) then return false end
	self.open[key] = { at = now, group = group, timeout = timeout }
	return true
end

function PendingGate:release(key) self.open[key] = nil end

function PendingGate:releaseGroup(group)
	for k, e in pairs(self.open) do if e.group == group then self.open[k] = nil end end
end

function PendingGate:releaseAll() self.open = {} end

return PendingGate
