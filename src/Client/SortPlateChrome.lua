--[[
	Client/SortPlateChrome.lua
	Dresses the Rank and Suit halves of the Sort toggle as two separate plates on the Gameplay v2 table, with ONE frame each
	(rules in Engine/SortPlateRules, tested).

	  loaded   the painted plate (TavernKit.paintedButton, PaintState "loaded") alone, with its icon and its word side by side
	  loading  (or failed) one flat dark plate (LoadFill) with a gold edge (GoldFrame), so the control is never bare text

	The word is drawn by the plate's own KitLabel (ButtonLabelTop) and the button's own copy of it stays hidden, so the word is never
	drawn twice. Icon first, a gap, then the word (Client/SortPlateGroup). The gold frame, its inner line and the corner diamonds exist
	only for the flat state; they are hidden the moment the picture has loaded.

	SortPlateChrome.dress(b, name, z)   build once (safe to call again)
	SortPlateChrome.show(b, on)         icon, word and plate chrome visible or not (the table phase only)
	SortPlateChrome.sync(b)             re-read the picture state (called by the attribute signal)
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("SortPlateRules"))

local M = {}

local function rgb(t) return Color3.fromRGB(t[1], t[2], t[3]) end

function M.sync(b)
	if not b then return end
	local on = b:GetAttribute("SortChromeOn") == true
	local r = Rules.plate(true, b:GetAttribute("PaintState"), false)
	local fill, gold = b:FindFirstChild("LoadFill"), b:FindFirstChild("GoldFrame")
	if fill then fill.Visible = on and r.flatFill end
	if gold then gold.Visible = on and r.goldFrame end
end

function M.show(b, on)
	if not b then return end
	b:SetAttribute("SortChromeOn", on == true)
	for _, kn in ipairs({ "KitIcon", "KitLabel" }) do
		local kc = b:FindFirstChild(kn)
		if kc then kc.Visible = on == true end
	end
	M.sync(b)
end

function M.dress(b, name, z, Kit, attachGroup)
	if not b or b:GetAttribute("SortChromeBuilt") then return end
	b:SetAttribute("SortChromeBuilt", true)
	if not b:FindFirstChildOfClass("UICorner") then
		local uc = Instance.new("UICorner"); uc.CornerRadius = UDim.new(0, 8); uc.Parent = b
	end
	b.TextColor3 = rgb(Rules.CREAM)
	b.TextStrokeColor3 = Color3.fromRGB(20, 12, 6)

	-- the flat plate for the loading and failed states: a dark wood fill and a gold edge, in ONE frame
	local fill = Instance.new("Frame")
	fill.Name = "LoadFill"; fill.BorderSizePixel = 0; fill.Active = false
	fill.BackgroundColor3 = Color3.fromRGB(78, 50, 26)
	fill.Size = UDim2.fromScale(1, 1); fill.ZIndex = z
	local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(0, 8); fc.Parent = fill
	fill.Parent = b
	local gf = Instance.new("Frame")
	gf.Name = "GoldFrame"; gf.BackgroundTransparency = 1; gf.BorderSizePixel = 0; gf.Active = false
	gf.Size = UDim2.fromScale(1, 1); gf.ZIndex = z + 2
	local gc = Instance.new("UICorner"); gc.CornerRadius = UDim.new(0, 8); gc.Parent = gf
	local gs = Instance.new("UIStroke"); gs.Thickness = 2; gs.Color = Color3.fromRGB(176, 134, 56); gs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; gs.Parent = gf
	gf.Parent = b

	pcall(function() Kit.paintedButton(b, "secondary") end) -- sets PaintState loading, then loaded or failed
	b:GetAttributeChangedSignal("PaintState"):Connect(function() M.sync(b) end)
	pcall(function() require(script.Parent.ButtonLabelTop).attach(b) end) -- the word is drawn by KitLabel; the button's own copy stays hidden

	local ink = rgb(Rules.GOLD)
	local ic = Kit.icon(b, name == "SortRank" and "bars" or "spade", 0.2)
	if ic and ic:IsA("ImageLabel") then -- a bare gold glyph in the icon's box (the painted icon sits on a dark disc)
		ic.ImageTransparency = 1
		if name == "SortRank" then
			for i, wf in ipairs({ 1, 0.7, 0.45 }) do
				local bar = Instance.new("Frame"); bar.Name = "GlyphBar"; bar.BorderSizePixel = 0; bar.Active = false; bar.BackgroundColor3 = ink
				bar.Size = UDim2.fromScale(0.8 * wf, 0.16); bar.Position = UDim2.fromScale(0.1, 0.16 + (i - 1) * 0.27); bar.ZIndex = z + 3; bar.Parent = ic
			end
		else
			local g = Instance.new("TextLabel"); g.Name = "GlyphSpade"; g.BackgroundTransparency = 1; g.Size = UDim2.fromScale(1, 1); g.Text = utf8.char(0x2660)
			g.Font = Enum.Font.GothamBold; g.TextScaled = true; g.TextColor3 = ink; g.TextStrokeTransparency = 1; g.ZIndex = z + 3; g.Active = false; g.Parent = ic
		end
	end
	if attachGroup then pcall(attachGroup, b) end
	M.sync(b)
end

return M
