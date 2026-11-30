--[[
	Client/ShopPurse.lua
	The Counter hides the round sidebar, so the player's Tips stay visible on the same painted Tips plate and bulb as the table
	(TavernKit pill, `wh_target` picture, `bulb` icon) in the top right corner of the Shop. One call per rebuild:
	ShopPurse.update(shopFrame, tips). A missing picture keeps the kit pill (wood fill, gold trim).
]]

local ShopPurse = {}

local NAME = "PursePlate"

local function place(shopFrame, plate)
	-- where the Counter layout puts it: top right, or under the tabs on a narrow window (Engine/ShopSceneLayout purse)
	local size = shopFrame.AbsoluteSize
	if size.X > 0 and size.Y > 0 then
		local ok, r = pcall(function() return require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ShopSceneLayout")).rects(size.X, size.Y).purse end)
		if ok and r then
			plate.Position = UDim2.fromOffset(r.x, r.y)
			plate.Size = UDim2.fromOffset(r.w, r.h)
		end
	end
end

function ShopPurse.update(shopFrame, tips)
	local plate = shopFrame:FindFirstChild(NAME)
	if not plate then
		local Kit = require(script.Parent.TavernKit)
		plate = Kit.pill(shopFrame, "", "wood")
		plate.Name = NAME
		plate.AnchorPoint = Vector2.new(0, 0)
		plate.Size = UDim2.fromOffset(170, 44)
		plate.Position = UDim2.fromOffset(shopFrame.AbsoluteSize.X - 186, 6)
		plate.ZIndex = 12
		shopFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() place(shopFrame, plate) end)
		local word = plate:FindFirstChild("Word")
		if word then word.TextSize = 20; word.ZIndex = 14 end
		pcall(function()
			Kit.painted(plate, "wh_target")
			local bulb = Kit.icon(plate, "bulb")
			if bulb and word and not word:FindFirstChild("KitIconPad") then
				local up = Instance.new("UIPadding"); up.Name = "KitIconPad"; up.PaddingLeft = UDim.new(0.18, 0); up.Parent = word
			end
		end)
	end
	place(shopFrame, plate)
	local word = plate:FindFirstChild("Word")
	if word then word.Text = string.format("Tips  %d", math.floor(tips or 0)) end
	return plate
end

return ShopPurse
