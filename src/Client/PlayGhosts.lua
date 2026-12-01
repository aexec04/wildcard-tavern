--[[
	Client/PlayGhosts.lua
	The card copies a Play Hand reveal flies and scores with (ScorePopup). They are cloned straight under the screen root, in
	the flight layer, so the hand rebuild that follows the server reply cannot cut them off and the played card's slot is left
	free to leave the hand row (Client/HandClose).

	build(args) -> { { card, ghost, scale, isPlayed, visualPosition }, ... } sorted left to right on screen
	    args.root, args.hand (state.hand), args.indices ({ rawIndex... } played), args.wild (preview.wildcardResolution),
	    args.cardButtons / args.cardVisualPosition (the hand's live buttons), args.breakdown (preview.breakdown),
	    args.CardFace, args.PlayReport, args.rankNames, args.suitSymbols, args.redSuits

	Cost: a copy is made only for a card the reveal will touch. Every played card gets one; a held card gets one only when the
	score breakdown names it (Iron Garnish). The old pass copied the whole hand (8 copies, each with a rebuilt face) in the click
	frame, which was the hitch on pressing Play Hand. A held card with no copy is simply not animated (ScorePopup falls back to the
	centre popup, as for any source it cannot find). The played cards' real buttons are hidden at once (their copy replaces them).
]]

local M = {}

local function named(card, breakdown)
	if not breakdown then return false end
	for _, entry in ipairs(breakdown) do
		local s = entry.source
		if s and s.type == "heldCard" and type(s.card) == "table"
			and (s.card == card or (s.card.rank == card.rank and s.card.suit == card.suit)) then
			return true
		end
	end
	return false
end
M.heldNamed = named

local DROP = { HoverRim = true, HoverBrighten = true, HoverShineClip = true, ContactShadow = true }

-- Clone skips a non-Archivable child, so the parts the copy throws away anyway (the old CardFace, which CardFace.build replaces, the pick
-- outline, hover rim and contact shadow) are never copied, instead of copied and then destroyed
local function cloneLean(button)
	local skipped = {}
	for _, d in ipairs(button:GetChildren()) do
		if d.Name == "CardFace" or d:IsA("UIStroke") or DROP[d.Name] then
			skipped[#skipped + 1] = { d, d.Archivable }
			d.Archivable = false
		end
	end
	local ghost = button:Clone()
	for _, s in ipairs(skipped) do s[1].Archivable = s[2] end
	return ghost
end

function M.build(args)
	local root, hand = args.root, args.hand
	local playedSet = {}
	for _, index in ipairs(args.indices) do playedSet[index] = true end
	local out = {}
	for index, card in ipairs(hand) do
		local button = args.cardButtons[index]
		local isPlayed = playedSet[index] == true
		if button and button.Parent and (isPlayed or named(card, args.breakdown)) then
			local absPos, absSize = button.AbsolutePosition, button.AbsoluteSize
			local ghost = cloneLean(button)
			ghost.Name = "ScoreGhost"
			ghost.Active = false
			ghost.AutoButtonColor = false
			for _, d in ipairs(ghost:GetChildren()) do -- the real card's pick outline, hover rim and contact shadow are not the copy's
				if d:IsA("UIStroke") or DROP[d.Name] then d:Destroy() end
			end
			ghost.AnchorPoint = Vector2.new(0, 0)
			ghost.Position = UDim2.fromOffset(absPos.X, absPos.Y)
			ghost.Size = UDim2.fromOffset(absSize.X, absSize.Y)
			ghost.ZIndex = 30
			-- Global ZIndex layering: a child does not inherit its parent's layer, so every cloned piece rises with the copy
			for _, piece in ipairs(ghost:GetDescendants()) do
				if piece:IsA("GuiObject") then piece.ZIndex = 30 + math.max(0, piece.ZIndex - 1) end
			end
			-- a fresh face from this card's own rank and suit, topmost (ZIndex 40): never trust what the clone inherited
			local faceRank, faceSuit, mystery = args.PlayReport.ghostFace(card, isPlayed, args.wild)
			args.CardFace.build(ghost, args.rankNames[faceRank] or tostring(faceRank), args.suitSymbols[faceSuit] or "?",
				args.redSuits[faceSuit] == true, 40, mystery, card)
			ghost.Visible = isPlayed -- a held copy only appears for its own beat
			ghost.Parent = root
			local scale = ghost:FindFirstChildOfClass("UIScale")
			if not scale then
				scale = Instance.new("UIScale")
				scale.Parent = ghost
			end
			out[#out + 1] = {
				card = card, ghost = ghost, scale = scale, isPlayed = isPlayed,
				visualPosition = args.cardVisualPosition[index] or index,
			}
			if isPlayed then button.Visible = false end
		end
	end
	table.sort(out, function(a, b) return a.visualPosition < b.visualPosition end)
	return out
end

return M
