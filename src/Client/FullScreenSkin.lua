--[[
	Client/FullScreenSkin.lua
	The per Card Set look of the other full screens (Settings, Quests, Daily Rewards, Badges, Night Clear, Shop summary, Round Select plates), reusing the
	Run Over skin system (Shared/Engine/RunOverSkins data, Client/RunOverSkin pieces). One call dresses one panel:
	  FullScreenSkin.apply(panel, { title = TextLabel, hide = { objects }, ink = { labels that take the set's gold } }) -> skin or nil
	The panel gets the set's dark fill, its painted frame standing outside it (never past the screen edge), a crest on top and a ribbon behind the title.
	Classic (and any set without a skin) calls clear, which puts every changed property back, so the old look is exactly as before.
	FullScreenSkin.clear(panel)
	No tween anywhere, so Calm mode and Reduce motion need nothing extra.
]]

local RunOverSkin = require(script.Parent.RunOverSkin)
local Skins = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("RunOverSkins"))

local M = {}
local state = setmetatable({}, { __mode = "k" }) -- panel -> { skin, opts, conn }

local function rgb(t) return Color3.fromRGB(t[1], t[2], t[3]) end
local NAMES = { "SkinFrame", "SkinCrest", "SkinBanner" }

function M.clear(panel)
	if not panel then return end
	for _, n in ipairs(NAMES) do
		local o = panel:FindFirstChild(n)
		if o then o:Destroy() end
	end
	local st = state[panel]
	if st and st.conn then st.conn:Disconnect() end
	state[panel] = nil
	if panel:GetAttribute("SkinOrigColor") then
		panel.BackgroundColor3 = panel:GetAttribute("SkinOrigColor")
		panel.BackgroundTransparency = panel:GetAttribute("SkinOrigTrans") or 0
		panel:SetAttribute("SkinOrigColor", nil)
	end
	for _, d in ipairs(panel:GetDescendants()) do
		if d:GetAttribute("SkinHid") then d.Visible = true d:SetAttribute("SkinHid", nil) end
		local ink = d:GetAttribute("SkinOrigInk")
		if ink then d.TextColor3 = ink d:SetAttribute("SkinOrigInk", nil) end
		if d:GetAttribute("SkinOffStroke") then d.Enabled = true d:SetAttribute("SkinOffStroke", nil) end
	end
	for _, d in ipairs(panel:GetChildren()) do
		if d:GetAttribute("SkinOffStroke") then d.Enabled = true d:SetAttribute("SkinOffStroke", nil) end
	end
end

-- room the frame may take outside the panel: up to OUTER px, never past the screen edge (a phone panel nearly fills the screen)
local function outerOf(panel)
	local gui = panel:FindFirstAncestorOfClass("ScreenGui")
	local sg = gui and gui.AbsoluteSize or Vector2.new(1920, 1080)
	local p, s = panel.AbsolutePosition, panel.AbsoluteSize
	if s.X <= 0 then return Skins.OUTER end
	local room = math.min(p.X, p.Y, sg.X - (p.X + s.X), sg.Y - (p.Y + s.Y))
	return math.clamp(math.floor(room), 8, Skins.OUTER)
end

local function layout(panel)
	local st = state[panel]
	if not st then return end
	local skin = st.skin
	local out = outerOf(panel)
	local frame = panel:FindFirstChild("SkinFrame")
	if frame then
		local F = skin.frame
		frame.SliceScale = (out + 20) / math.max(F.l, F.r, F.t, F.b)
		frame.Position = UDim2.fromOffset(-out, -out)
		frame.Size = UDim2.new(1, 2 * out, 1, 2 * out)
	end
	local crest = panel:FindFirstChild("SkinCrest")
	if crest then crest.Position = UDim2.new(0.5, -30, 0, -out - 10) end
	local banner = panel:FindFirstChild("SkinBanner")
	if banner then
		local W = panel.AbsoluteSize.X
		local bw = math.clamp(W - 96, 120, 460)
		banner.Position = UDim2.new(0.5, -bw / 2, 0, 0)
		banner.Size = UDim2.fromOffset(bw, banner.Size.Y.Offset)
		local inset = banner:FindFirstChild("Inset")
		if inset then
			local capPx = math.floor(skin.banner.cap * banner.Size.Y.Offset / skin.banner.h)
			inset.Size = UDim2.fromOffset(math.max(4, bw - 2 * capPx), inset.Size.Y.Offset)
		end
	end
end

function M.apply(panel, opts)
	opts = opts or {}
	if not panel then return nil end
	local skin = RunOverSkin.active()
	if not skin then M.clear(panel) return nil end
	M.clear(panel)
	local P = skin.palette
	state[panel] = { skin = skin, opts = opts }
	panel:SetAttribute("SkinOrigColor", panel.BackgroundColor3)
	panel:SetAttribute("SkinOrigTrans", panel.BackgroundTransparency)
	panel.BackgroundColor3 = rgb(P.panel)
	panel.BackgroundTransparency = 0
	-- painted wood art, scrims and flat strokes of the classic panel hide while the set plate is on
	local function hide(o)
		if o and o:IsA("GuiObject") and o.Visible then o.Visible = false o:SetAttribute("SkinHid", true) end
	end
	for _, d in ipairs(panel:GetChildren()) do
		if d.Name:find("^PanelArt") or d.Name == "PanelScrim" or d.Name == "SetTitleBand" then hide(d) end
		if d:IsA("UIStroke") and d.Enabled then d.Enabled = false d:SetAttribute("SkinOffStroke", true) end
	end
	for _, o in ipairs(opts.hide or {}) do hide(o) end

	local frame = RunOverSkin.layer(panel, "SkinFrame", "ImageLabel", panel.ZIndex + 5)
	frame.BackgroundTransparency = 1
	frame.Image = skin.frame.image
	frame.ScaleType = Enum.ScaleType.Slice
	local F = skin.frame
	frame.SliceCenter = Rect.new(F.l, F.t, F.w - F.r, F.h - F.b)
	frame.Visible = true
	if skin.crest then
		local crest = RunOverSkin.layer(panel, "SkinCrest", "ImageLabel", panel.ZIndex + 7)
		crest.BackgroundTransparency = 1
		crest.Image = skin.crest
		crest.ImageColor3 = Color3.fromRGB(190, 225, 255)
		crest.ScaleType = Enum.ScaleType.Fit
		crest.Size = UDim2.fromOffset(60, 60)
		crest.Visible = true
	end
	if opts.title then
		local banner = RunOverSkin.ribbon(panel, "SkinBanner", skin, 0, 0, 300, opts.titleH or 40, panel.ZIndex + 1)
		banner.Visible = true
		local t = opts.title
		t:SetAttribute("SkinOrigInk", t.TextColor3)
		t.ZIndex = panel.ZIndex + 4
		t.TextColor3 = rgb(P.text)
		t.TextXAlignment = Enum.TextXAlignment.Center
	end
	for _, l in ipairs(opts.ink or {}) do
		l:SetAttribute("SkinOrigInk", l.TextColor3)
		l.TextColor3 = rgb(P.gold)
	end
	layout(panel)
	local c1 = panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() layout(panel) end)
	local c2 = panel:GetPropertyChangedSignal("AbsolutePosition"):Connect(function() layout(panel) end) -- the pop in moves the panel
	state[panel].conn = { Disconnect = function() c1:Disconnect() c2:Disconnect() end }
	return skin
end

return M
