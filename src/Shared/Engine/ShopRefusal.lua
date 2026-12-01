--[[
	Shared/Engine/ShopRefusal.lua
	One line of text for every way the Counter can say no to Reroll or Haggle, so a click is never met with silence, and the
	words on the two controls. Pure (tested); the server turns a refusal into a notice the client shows on the Counter.

	  ShopRefusal.reroll(phaseOk, pendingPack, tips, cost) -> nil when allowed, else the reason
	  ShopRefusal.haggle(code)                             -> the reason for a Haggle.canStart / Haggle.start code
	  ShopRefusal.rerollLabel(cost)                        -> "Reroll 3"
	  ShopRefusal.haggleLabel(view)                        -> "Haggle" or "Haggled" (view = Haggle.view)
	  ShopRefusal.haggleDenied(view, usedLine)             -> why a click on Haggle does nothing right now, or nil (usedLine: what the visit's haggle did)
	  ShopRefusal.hiddenCodes                              codes after which the Haggle control is not shown at all
]]

local ShopRefusal = {}
ShopRefusal.labels = require(script.Parent.HaggleLabels) -- the words of the Haggle chooser and bar

ShopRefusal.REASONS = {
	wrong_phase = "The Counter is closed right now.",
	ranked = "No haggling on a ranked board.",
	tutorial = "No haggling in the tutorial.",
	pack_open = "Finish opening your pack first.",
	used = "You already haggled this visit.",
	bad_item = "That item is no longer on offer.",
	not_open = "The haggle bar is not open.",
	fixed_price = "House Passes have a fixed price. Only Patrons and Packs can be haggled.",
	tips = "Not enough tips to reroll.",
	slow = "One moment, the Counter is busy.",
}

-- The Haggle control does not exist on these boards or in the tutorial, so it is not drawn there.
ShopRefusal.hiddenCodes = { ranked = true, tutorial = true, wrong_phase = true }

function ShopRefusal.reroll(phaseOk, pendingPack, tips, cost)
	if not phaseOk then return ShopRefusal.REASONS.wrong_phase end
	if pendingPack then return ShopRefusal.REASONS.pack_open end
	if (tips or 0) < (cost or 0) then return ShopRefusal.REASONS.tips end
	return nil
end

function ShopRefusal.haggle(code)
	return ShopRefusal.REASONS[code] or "The shop cannot do that right now."
end

function ShopRefusal.rerollLabel(cost)
	return string.format("Reroll %d", math.floor(cost or 0))
end

function ShopRefusal.haggleLabel(view)
	if view and view.used then return "Haggled" end
	return "Haggle"
end

-- nil when a click on Haggle should open the chooser; otherwise the one line to show.
function ShopRefusal.haggleDenied(view, usedLine)
	if not view then return ShopRefusal.REASONS.wrong_phase end
	if view.available then return nil end
	if view.open then return nil end -- the bar is already up
	if view.used and type(usedLine) == "string" and usedLine ~= "" then return usedLine end -- says what the one haggle did
	return ShopRefusal.haggle(view.reason or (view.used and "used") or "wrong_phase")
end

return ShopRefusal
