--[[
	Client/RecipeFlourish.lua
	The short flourish when a Recipe is used: a copy of the recipe card lifts from its shelf spot to the table centre, the wax seal
	breaks (two shards fly apart, 0.3 s) and the card fades. Calm mode and Reduce motion (ClientSettings reduceShake, which Reduce Motion
	also sets) play nothing at all. Purely visual: the real use is the UseRecipe remote the shelf already fired.

	play(layer, cardButton, stageRect) -> true when a flourish started
]]

local TweenService = game:GetService("TweenService")
local ClientSettings = require(script.Parent.ClientSettings)

local M = {}
M.LIFT_TIME, M.BREAK_TIME = 0.4, 0.3
local okShelf, SHELF = pcall(function()
	return require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("RecipeShelfArt"))
end)
if not okShelf or type(SHELF) ~= "table" then okShelf, SHELF = false, {} end

function M.play(layer, card, stage)
	if not layer or not card or not card.Parent then return false end
	if ClientSettings.get("reduceShake") == true then return false end
	local pos, size = card.AbsolutePosition, card.AbsoluteSize
	local base = layer.AbsolutePosition
	local ghost = Instance.new("CanvasGroup")
	ghost.Name = "RecipeFlourish"
	ghost.BackgroundTransparency = 1
	ghost.Active = false
	ghost.ZIndex = card.ZIndex + 20
	ghost.Size = UDim2.fromOffset(size.X, size.Y)
	ghost.Position = UDim2.fromOffset(pos.X - base.X, pos.Y - base.Y)
	ghost.Parent = layer
	local copy = card:Clone()
	copy.Name = "Card"
	copy.Active = false
	copy.Position = UDim2.fromOffset(0, 0)
	copy.Size = UDim2.fromScale(1, 1)
	copy.Visible = true
	copy.Parent = ghost
	local cx = stage and (stage.x + stage.w / 2) or (layer.AbsoluteSize.X / 2)
	local cy = stage and (stage.y + stage.h / 2) or (layer.AbsoluteSize.Y / 2)
	local tw, th = size.X * 1.3, size.Y * 1.3
	local lift = TweenService:Create(ghost, TweenInfo.new(M.LIFT_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.fromOffset(cx - tw / 2, cy - th / 2), Size = UDim2.fromOffset(tw, th),
	})
	lift.Completed:Connect(function()
		-- the seal breaks: the whole seal swaps for two shards that fly apart while the card fades
		local seal = copy:FindFirstChild("Seal")
		local sx, sy = tw / 2, 0
		-- painted seal: the same spot shows the broken seal picture for the break time (the code drawn shards stay as the fallback)
		local sealArt = seal and seal:FindFirstChild("SealArt")
		local brokenId = okShelf and SHELF.recipe_seal_broken
		local paintedBreak = sealArt ~= nil and sealArt.Visible and brokenId ~= nil
		if paintedBreak then
			sealArt.Image = brokenId
			sealArt.Size = UDim2.fromScale(1.3, 1.3)
			sealArt.Position = UDim2.fromScale(-0.15, -0.15)
		elseif seal then
			seal.Visible = false
		end
		for i, dir in ipairs(paintedBreak and {} or { -1, 1 }) do
			local shard = Instance.new("Frame")
			shard.Name = "SealShard" .. i
			shard.BackgroundColor3 = Color3.fromRGB(150, 36, 36)
			shard.BorderSizePixel = 0
			shard.AnchorPoint = Vector2.new(0.5, 0.5)
			shard.Size = UDim2.fromOffset(11, 16)
			shard.Position = UDim2.fromOffset(sx + dir * 3, sy + 6)
			shard.Rotation = dir * 8
			shard.ZIndex = copy.ZIndex + 6
			local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 5); c.Parent = shard
			shard.Parent = ghost
			TweenService:Create(shard, TweenInfo.new(M.BREAK_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.fromOffset(sx + dir * 22, sy + 20), Rotation = dir * 40,
			}):Play()
		end
		local fade = TweenService:Create(ghost, TweenInfo.new(M.BREAK_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { GroupTransparency = 1 })
		fade.Completed:Connect(function() ghost:Destroy() end)
		fade:Play()
	end)
	lift:Play()
	return true
end

return M
