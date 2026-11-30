--[[
	Client/RoundSelectRuleIcon.lua
	The boss rule icon badge on the Round Select Boss card name plate: a 44 px painted or drawn badge (Engine/BossRuleIcons via
	Client/BossGlyph) at the plate's left edge; the plate is padded on the left so the name centres in the rest.
	RoundSelectRuleIcon.build(plate) -> icon, pad;  RoundSelectRuleIcon.update(entry, bossId or nil)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = {}

function M.build(plate)
	local ruleIcon = Instance.new("TextLabel")
	ruleIcon.Name = "BossRuleIcon"
	ruleIcon.Size = UDim2.fromOffset(44, 44)
	ruleIcon.AnchorPoint = Vector2.new(0, 0.5)
	ruleIcon.Position = UDim2.new(0, -50, 0.5, 0) -- the 52 px side padding shifts the origin; this lands the badge 2 px inside the plate
	ruleIcon.BackgroundTransparency = 1
	ruleIcon.Text = ""
	ruleIcon.Active = false
	ruleIcon.ZIndex = 12
	ruleIcon.Visible = false
	ruleIcon.Parent = plate
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = ruleIcon
	local pad = Instance.new("UIPadding")
	pad.Name = "RuleIconPad"
	pad.PaddingLeft = UDim.new(0, 0)
	pad.PaddingRight = UDim.new(0, 0)
	pad.Parent = plate
	return ruleIcon, pad
end

-- bossId nil: no badge (the rule is banned, its id is blank, or Boss Rounds are off)
function M.update(entry, bossId)
	local okI, drawnI = pcall(function()
		if not bossId then return false end
		local Icons = require(ReplicatedStorage.Shared.Engine.BossRuleIcons)
		local line = Icons.line(bossId)
		if line ~= "" and not entry.bossLabel.Text:find("^Rule banned") then entry.bossLabel.Text = line end
		return require(script.Parent.BossGlyph).apply(entry.ruleIcon, bossId, { 246, 196, 70 })
	end)
	local on = okI and drawnI == true
	entry.ruleIcon.Visible = on
	entry.ruleIcon.BackgroundTransparency = on and 0 or 1
	entry.namePad.PaddingLeft = UDim.new(0, on and 52 or 0) -- BossRuleIcons.NAME_PAD
	entry.namePad.PaddingRight = UDim.new(0, 0)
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
