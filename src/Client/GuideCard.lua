--[[
	Client/GuideCard.lua
	A sample playing card for the How to Play guide, drawn by the SAME function the game draws every card with
	(Client/CardFace.build, the one the hand, the deck viewer and the Poker Hands board use), so a Garnish, Special or Stamp
	looks in the guide exactly as it looks on the table, in the equipped Card Set.

	GuideCard.make(parent, card, w, h, zIndex, opts) -> Frame
	  card   { rank = 7, suit = "Hearts", garnish = id?, special = id?, stamp = id? }
	  opts   { dim = bool (kicker card, drawn faded), name = string }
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
	stroke.Color = Color3.fromRGB(90, 60, 30)
	stroke.Thickness = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = f
	pcall(function()
		CardFace.build(f, RANK_TEXT[card.rank] or tostring(card.rank), SUIT_SYMBOLS[card.suit] or "?",
			card.suit == "Hearts" or card.suit == "Diamonds", zIndex + 1, false, card)
	end)
	return f
end

return M
