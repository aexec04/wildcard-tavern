--[[
	Client/DeckPileView.lua
	The draw pile on the play table, drawn in code: an upright stack of card backs (no picture, no turn, no skew).

	DeckPileView.build(parent, z)                 -> Frame "DeckPile" with up to 4 card back layers, hidden until laid out
	DeckPileView.layout(pile, rect, stack)        place the frame on rect (Gameplay2Layout r.deck) and its layers by stack
	                                              ({ layers, off, cardW, cardH }): the top card at the top of the rect, each layer below it
	                                              shifted down by `off` px. No tweens, so Calm and Reduce motion see the same pile.
	DeckPileView.paint(pile, backId)              the equipped card back on every layer (the plain card back when it has no painted art)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local CardBacks = require(Engine:WaitForChild("CardBacks"))

local M = {}
M.MAX_LAYERS = 4

function M.build(parent, z)
	local pile = Instance.new("Frame")
	pile.Name = "DeckPile"
	pile.BackgroundTransparency = 1
	pile.BorderSizePixel = 0
	pile.Active = false
	pile.ZIndex = z
	pile.Rotation = 0
	pile.Parent = parent
	for i = 1, M.MAX_LAYERS do -- Layer1 is the bottom of the stack, the highest layer is the top card
		local card = Instance.new("ImageLabel")
		card.Name = "Layer" .. i
		card.BackgroundColor3 = Color3.fromRGB(70, 40, 60)
		card.BackgroundTransparency = 0
		card.BorderSizePixel = 0
		card.Active = false
		card.ScaleType = Enum.ScaleType.Crop
		card.ZIndex = z + i
		card.Visible = false
		card.Rotation = 0
		local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 6); corner.Parent = card
		local edge = Instance.new("UIStroke"); edge.Color = Color3.fromRGB(20, 12, 18); edge.Thickness = 1; edge.Transparency = 0.2; edge.Parent = card
		card.Parent = pile
	end
	return pile
end

function M.layout(pile, rect, stack)
	pile.Position = UDim2.fromOffset(rect.x, rect.y)
	pile.Size = UDim2.fromOffset(rect.w, rect.h)
	local layers = stack and stack.layers or 1
	local off = stack and stack.off or 2
	local cw, ch = stack and stack.cardW or rect.w, stack and stack.cardH or rect.h
	for i = 1, M.MAX_LAYERS do
		local card = pile:FindFirstChild("Layer" .. i)
		if card then
			card.Visible = i <= layers
			-- layer `layers` is the top card at y 0; each one below it sits `off` px lower
			card.Position = UDim2.fromOffset(0, (layers - i) * off)
			card.Size = UDim2.fromOffset(cw, ch)
		end
	end
end

function M.paint(pile, backId)
	backId = backId or CardBacks.DefaultId
	local key = tostring(backId)
	if pile:GetAttribute("PaintedBack") == key then return end
	pile:SetAttribute("PaintedBack", key)
	local ok, art = pcall(function() return require(script.Parent.CardBackView).imageFor(backId) end)
	local plain = nil
	pcall(function() plain = require(script.Parent.ArtAssets).cardBackTemplate end)
	local back = CardBacks.getById(backId or CardBacks.DefaultId)
	for i = 1, M.MAX_LAYERS do
		local card = pile:FindFirstChild("Layer" .. i)
		if card then
			card.Image = (ok and art) or plain or ""
			if back and back.colors and back.colors.base then
				local c = back.colors.base
				card.BackgroundColor3 = Color3.fromRGB(c[1], c[2], c[3])
			end
			card.ImageColor3 = (ok and art == nil and back and back.colors and back.colors.base) and Color3.new(1, 1, 1):Lerp(Color3.fromRGB(back.colors.base[1], back.colors.base[2], back.colors.base[3]), 0.6) or Color3.new(1, 1, 1)
		end
	end
end

return M
