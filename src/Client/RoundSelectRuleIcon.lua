--[[
	Client/RoundSelectRuleIcon.lua
	Round Select Boss card rule line and label lift. The card already shows the boss painted picture, so the name plate carries no
	small badge: the name stays centred on its plate.
	RoundSelectRuleIcon.update(entry, bossId or nil);  RoundSelectRuleIcon.lift(entry, bannedCard, cardWNow, cardW)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = {}

-- bossId nil: keep the card text as is (the rule is banned, its id is blank, or Boss Rounds are off)
function M.update(entry, bossId)
	if not bossId then return end
	pcall(function()
		local Icons = require(ReplicatedStorage.Shared.Engine.BossRuleIcons)
		local line = Icons.line(bossId)
		if line ~= "" and not entry.bossLabel.Text:find("^Rule banned") then entry.bossLabel.Text = line end
	end)
end

-- A long rule grows upward: lift the boss name and room labels so nothing is covered or cut.
function M.lift(entry, bannedCard, cardWNow, cardW)
	local fit = require(ReplicatedStorage.Shared.Engine.BossRuleFit)
	local okT, bounds = pcall(function()
		return game:GetService("TextService"):GetTextSize(entry.bossLabel.Text, entry.bossLabel.TextSize, Enum.Font.Gotham, Vector2.new(cardWNow - 20 - 16, 10000))
	end)
	local h = okT and (bounds.Y + fit.PAD) or fit.height(fit.lines(entry.bossLabel.Text, entry.bossLabel.TextSize, cardWNow - 36), entry.bossLabel.TextSize)
	entry.shiftBase0 = entry.shiftBase0 or { entry.shiftBase[1], entry.shiftBase[2] }
	local lift = cardWNow < cardW and math.max(0, h - 60) or fit.extra(h) -- the compact card reserves three 14 px lines
	if bannedCard then -- no rule text: the room plate settles just above the Target plate, an even gap, off the portrait
		lift = entry.shiftBase0[2] - (entry.shiftBase[5] - 36 - 8)
	end
	entry.shiftBase[1], entry.shiftBase[2] = entry.shiftBase0[1] - lift, entry.shiftBase0[2] - lift
end

return M
