--[[
	Client/RoundSelectScroll.lua
	The Round Select card row as a sideways swiping ScrollingFrame, for windows too narrow for three readable cards (Engine/RoundSelectLayout:
	metrics.scrolls). It stands HEADROOM px higher than the cards and pads them back down, so a hovered card has room above it and the cards stay
	where the layout puts them.

	build(parent)      -> ScrollingFrame   the row (the caller sets Position and Size, minus and plus HEADROOM)
	apply(row, met)    sets scrolling and the canvas from the layout metrics (met nil: no scrolling)
	toCard(row, w, h, i)  scrolls card i (1 to 3) into view in a w x h window
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RSL = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("RoundSelectLayout"))

local M = {}
M.HEADROOM = 10

function M.build(parent)
	local row = Instance.new("ScrollingFrame")
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.ScrollingDirection = Enum.ScrollingDirection.X
	row.ScrollBarThickness = 0
	row.ScrollingEnabled = false
	row.CanvasSize = UDim2.new()
	row.AutomaticCanvasSize = Enum.AutomaticSize.None
	row.ZIndex = 7
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, M.HEADROOM)
	pad.Parent = row
	row.Parent = parent
	return row
end

function M.apply(row, met)
	local on = met ~= nil and met.scrolls == true
	row.ScrollingEnabled = on
	row.CanvasSize = UDim2.fromOffset(on and met.canvasW or 0, 0)
	if not on then row.CanvasPosition = Vector2.new(0, 0) end
end

function M.toCard(row, w, h, i)
	pcall(function() row.CanvasPosition = Vector2.new(RSL.scrollTo(w, h, i), 0) end)
end

return M
