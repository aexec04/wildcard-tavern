--[[
	Client/GuideCard.lua
	A sample playing card for the How to Play guide, drawn by the SAME function the game draws every card with
	(Client/CardFace.build, the one the hand, the deck viewer and the Poker Hands board use), so a Garnish, Special or Stamp
	looks in the guide exactly as it looks on the table, in the equipped Card Set.

	GuideCard.make(parent, card, w, h, zIndex, opts) -> Frame
	  card   { rank = 7, suit = "Hearts", garnish = id?, special = id?, stamp = id? }
	  opts   { dim = bool (kicker card, drawn faded), name = string, gold = bool (thicker gold edge) }
]]

local CardFace = require(script.Parent.CardFace)
local Palette = require(script.Parent.Palette)

local M = {}

local SUIT_SYMBOLS = { Hearts = "♥", Diamonds = "♦", Clubs = "♣", Spades = "♠" }
local RANK_TEXT = { [11] = "J", [12] = "Q", [13] = "K", [14] = "A" }

function M.make(parent, card, w, h, zIndex, opts)
	opts = opts or {}
	local f = Instance.new("Frame")
	f.Name = opts.name or "GuideCard"
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = Palette.colors.cardBase
	f.BackgroundTransparency = opts.dim and 0.55 or 0
	f.BorderSizePixel = 0
	f.ZIndex = zIndex
	f.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = f
	local stroke = Instance.new("UIStroke")
	stroke.Color = opts.gold and Color3.fromRGB(214, 172, 88) or Color3.fromRGB(90, 60, 30) -- the After card wears a gold edge
	stroke.Thickness = opts.gold and 2 or 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = f
	pcall(function()
		CardFace.build(f, RANK_TEXT[card.rank] or tostring(card.rank), SUIT_SYMBOLS[card.suit] or "?",
			card.suit == "Hearts" or card.suit == "Diamonds", zIndex + 1, false, card)
	end)
	-- a Mark is not on the card face (the Deck view draws its corner badge), so the guide draws the same small badge top left
	if card.mark then
		pcall(function()
			local Engine = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine")
			local spec = require(Engine:WaitForChild("MarkBadge")).spec(card.mark)
			if not spec then return end
			local side = math.max(16, math.floor(w * 0.34))
			local badge = Instance.new("Frame")
			badge.Name = "MarkBadge"
			badge.Size = UDim2.fromOffset(side, side)
			badge.Position = UDim2.fromOffset(2, 2)
			badge.BackgroundColor3 = Color3.fromRGB(spec.fill[1], spec.fill[2], spec.fill[3])
			badge.BorderSizePixel = 0
			badge.ZIndex = zIndex + 6
			badge.Parent = f
			local bc = Instance.new("UICorner")
			bc.CornerRadius = UDim.new(0, 4)
			bc.Parent = badge
			local bs = Instance.new("UIStroke")
			bs.Color = Color3.fromRGB(spec.edge[1], spec.edge[2], spec.edge[3])
			bs.Thickness = 1.5
			bs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			bs.Parent = badge
			local paintedId = require(Engine:WaitForChild("ContentArt")).getImageId("mark_badges", card.mark)
			if paintedId then
				local pic = Instance.new("ImageLabel")
				pic.Name = "MarkBadgeArt"
				pic.Size = UDim2.new(1, -2, 1, -2)
				pic.Position = UDim2.fromOffset(1, 1)
				pic.BackgroundTransparency = 1
				pic.Image = paintedId
				pic.ScaleType = Enum.ScaleType.Fit
				pic.ZIndex = zIndex + 7
				pic.Parent = badge
			else
				local l = Instance.new("TextLabel")
				l.Size = UDim2.fromScale(1, 1)
				l.BackgroundTransparency = 1
				l.Font = Enum.Font.GothamBold
				l.TextSize = math.max(12, math.floor(side * 0.7))
				l.TextColor3 = Color3.fromRGB(spec.ink[1], spec.ink[2], spec.ink[3])
				l.Text = spec.letter
				l.ZIndex = zIndex + 7
				l.Parent = badge
			end
		end)
	end
	return f
end

return M
