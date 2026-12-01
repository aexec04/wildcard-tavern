--[[
	Client/RoundSelectRuleIcon.lua
	Round Select Boss card rule line: the rule's painted icon (Engine/BossRuleIconArt, ContentArt "boss_rule_icons") sits at the left of the
	rule words in the same row; with no picture the words take the whole row.
	RoundSelectRuleIcon.update(entry, bossId or nil)
	RoundSelectRuleIcon.lift(entry, bannedCard, cardWNow, cardW)   kept for callers: the rows are fixed now (Engine/RoundSelectLayout.offsets), nothing lifts
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = {}
M.ICON = 26

local function iconOf(entry)
	local icon = entry.ruleIcon
	if icon and icon.Parent then return icon end
	icon = Instance.new("ImageLabel")
	icon.Name = "RuleIcon"
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Size = UDim2.new(0, M.ICON, 0, M.ICON)
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.ScaleType = Enum.ScaleType.Fit
	icon.ZIndex = 11
	icon.Visible = false
	icon.Parent = entry.panel
	entry.ruleIcon = icon
	return icon
end

-- The rule row: icon at the left edge, the words right of it. Both stay inside the card (the words are the row minus the icon and a 6 px gap).
local function place(entry, withIcon)
	local label = entry.bossLabel
	local icon = iconOf(entry)
	local row = label.Position.Y.Offset
	local h = label.Size.Y.Offset
	icon.Visible = withIcon
	icon.Position = UDim2.new(0, 10, 1, row - h / 2)
	label.Size = UDim2.new(1, withIcon and -(20 + M.ICON + 6) or -20, 0, h)
	label.Position = UDim2.new(0.5, withIcon and (M.ICON + 6) / 2 or 0, 1, row)
end

-- bossId nil: keep the card text as is (the rule is banned, its id is blank, or Boss Rounds are off)
function M.update(entry, bossId)
	local id
	if bossId then
		local ok, art = pcall(function() return require(ReplicatedStorage.Shared.Engine.ContentArt).getImageId("boss_rule_icons", bossId) end)
		id = ok and art or nil
	end
	local icon = iconOf(entry)
	icon.Image = id or ""
	place(entry, id ~= nil)
end

function M.lift() end

return M
