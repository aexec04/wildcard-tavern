--[[
	Client/DeckHitFX.lua
	Hover and press feel for the table's deck pile. The click catcher (the hit target) never moves or turns: only the painted pile
	picture scales under it (1.06 on hover, 0.97 while pressed). Wired once per catcher.
]]

local TweenService = game:GetService("TweenService")
local ClientSettings = require(script.Parent.ClientSettings)

local M = {}

function M.wire(catcher, art)
	if catcher:GetAttribute("ArtHover") then return end
	catcher:SetAttribute("ArtHover", true)
	local us = Instance.new("UIScale")
	us.Name = "HoverScale"
	us.Parent = art
	local function to(sc, t) TweenService:Create(us, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = sc }):Play() end
	catcher.MouseEnter:Connect(function() if not ClientSettings.get("reduceShake") then to(1.06, 0.12) end end)
	catcher.MouseLeave:Connect(function() to(1, 0.15) end)
	catcher.MouseButton1Down:Connect(function() to(0.97, 0.06) end)
	catcher.MouseButton1Click:Connect(function() to(1, 0.1) end)
end

-- the catcher takes the layout's tap rect (relative to the widget, which sits on `pile`) and rides above everything but the popups
function M.place(widget, catcher, art, hit, pile)
	catcher.Size = UDim2.fromOffset(hit.w, hit.h)
	catcher.Position = UDim2.fromOffset(hit.x - pile.x, hit.y - pile.y)
	catcher.Active = true; catcher.AutoButtonColor = false; catcher.Visible = true
	catcher.ZIndex = 15 -- over the pile art, the plate, the hand cards (6 to 9) and the buttons, under every popup (20 and up)
	widget:SetAttribute("TableHit", true) -- DeckWidget keeps the catcher still on hover (no lift, no wiggle)
	M.wire(catcher, art)
end

-- the table stands down: the old full-widget catcher comes back
function M.release(widget)
	widget:SetAttribute("TableHit", nil)
	local cc = widget:FindFirstChild("ClickCatcher")
	if cc then cc.ZIndex = 3; cc.Size = UDim2.fromScale(1, 1); cc.Position = UDim2.fromOffset(0, 0) end
end

return M
