--[[
	Client/RunOverSkin.lua
	Draws the Card Set skin of the Run Over screen (Shared/Engine/RunOverSkins is the data). GameOver.lua keeps the layout and the words; this
	module adds the pictures around them, all in the content frame so they scale with it:
	  frame      the set's painted panel frame, nine-sliced, standing OUTER px outside the panel, with a crest on top
	  banner     painted ends and a dark inset behind the title
	  plates     dark facts plate and dark inset plates for Patrons and boons, ribbons behind the section headings, gold unlock pills
	  icons      a round medallion in front of every fact row and on the secondary buttons
	  sweep      hides any plate picture that belongs to no visible button (the ghost plates below the panel)
	RunOverSkin.active()     the skin of the Card Set whose plates are drawn now, or nil (classic keeps the existing look)
	RunOverSkin.prepare(skin) sets the layout gutters (icon column, frame margin) before the layout is computed
	RunOverSkin.apply(ctx)   dresses the screen after the layout (ctx names the live objects, see GameOver.lua)
	RunOverSkin.factIcon(parent, skin, kind, y, rowH)
	No tween anywhere, so Calm mode and Reduce motion need nothing extra.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local Skins = require(Engine:WaitForChild("RunOverSkins"))
local RunOverLayout = require(Engine:WaitForChild("RunOverLayout"))

local M = {}

local function rgb(t) return Color3.fromRGB(t[1], t[2], t[3]) end

function M.active()
	local ok, sid = pcall(function() return require(script.Parent.TavernKit).plateSetId() end)
	if not ok or not sid then return nil end
	return Skins.get(sid)
end

function M.iconKind(tag) return tag and Skins.FACT_ICON[tag] or nil end -- a fact row tag -> its icon kind

function M.prepare(skin)
	RunOverLayout.ICON_GUTTER = skin and Skins.ICON_GUTTER or 0
	RunOverLayout.OUTER = skin and Skins.OUTER or 0
	RunOverLayout.MAX_BTN_ASPECT = skin and Skins.MAX_ASPECT or nil
end

local function layer(parent, name, class, z)
	local o = parent:FindFirstChild(name)
	if o and o.ClassName ~= class then o:Destroy() o = nil end
	if not o then
		o = Instance.new(class)
		o.Name = name
		o.BorderSizePixel = 0
		o.Active = false
		o.Parent = parent
	end
	o.ZIndex = z
	return o
end

local function corner(o, r)
	local c = o:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	c.CornerRadius = r
	c.Parent = o
end
local function stroke(o, color, thick)
	local s = o:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	s.Color, s.Thickness, s.ApplyStrokeMode = color, thick, Enum.ApplyStrokeMode.Border
	s.Parent = o
end
local function pos(o, x, y, w, h)
	o.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
	o.Size = UDim2.fromOffset(math.floor(w + 0.5), math.floor(h + 0.5))
end

-- a nine-sliced painted banner (painted ends, plain middle) with a dark inset between the ends so the words stand on a known dark fill
local function ribbon(parent, name, skin, x, y, w, h, z)
	local art = layer(parent, name, "ImageLabel", z)
	art.BackgroundTransparency = 1
	art.Image = skin.banner.image
	art.ImageColor3 = rgb(skin.banner.tint)
	art.ScaleType = Enum.ScaleType.Slice
	local cap, bw, bh = skin.banner.cap, skin.banner.w, skin.banner.h
	art.SliceCenter = Rect.new(cap, math.floor(bh * 0.34), bw - cap, math.floor(bh * 0.66))
	art.SliceScale = h / bh
	pos(art, x, y, w, h)
	art.Visible = true
	local capPx = math.floor(cap * h / bh)
	local inset = layer(art, "Inset", "Frame", z + 1)
	inset.BackgroundColor3 = rgb(skin.palette.ribbon)
	inset.BackgroundTransparency = 0.05
	inset.Position = UDim2.fromOffset(capPx, math.floor(h * 0.14))
	inset.Size = UDim2.fromOffset(math.max(4, w - 2 * capPx), math.floor(h * 0.72))
	corner(inset, UDim.new(0, 6))
	return art
end

M.ribbon, M.layer, M.corner, M.stroke = ribbon, layer, corner, stroke -- shared with Client/FullScreenSkin (the other full screens)

-- a round medallion holding a painted icon
function M.medallion(parent, skin, kind, x, y, size, z)
	local image = skin.icons[kind]
	if not image then return nil end
	local m = layer(parent, "Icon_" .. kind, "Frame", z)
	m:SetAttribute("RunOverBaseZ", z) -- the screen lift adds 5000 to this; a medallion on a button stays above the plate picture
	m.BackgroundColor3 = rgb(skin.palette.inset)
	m.BackgroundTransparency = 0
	pos(m, x, y, size, size)
	corner(m, UDim.new(0.5, 0))
	stroke(m, rgb(skin.palette.gold), 1.5)
	local img = layer(m, "Art", "ImageLabel", z + 1)
	img:SetAttribute("RunOverBaseZ", z + 1)
	img.BackgroundTransparency = 1
	img.Image = image
	img.ScaleType = Enum.ScaleType.Crop
	img.Size = UDim2.fromScale(1, 1)
	corner(img, UDim.new(0.5, 0))
	m.Visible = true
	return m
end

-- the icon in front of one fact row (rowH is the row height; the medallion hangs at the top of the first line)
function M.factIcon(parent, skin, kind, y, rowH)
	local size = Skins.ICON_SIZE
	local m = M.medallion(parent, skin, kind, 6, y + math.floor((19 - size) / 2), size, 24)
	if m then m.Name = "FactIcon" end
	return m
end

-- Holds a label's colour against the plate systems that restyle buttons later (a Card Set preview or skin change): while the attribute SkinInk is
-- set the colour is forced back; M.release clears it when the classic look is drawn.
function M.pin(obj, color)
	if obj:GetAttribute("SkinInkOrig") == nil then obj:SetAttribute("SkinInkOrig", obj.TextColor3) end -- the classic word colour, put back by release
	obj.TextColor3 = color
	obj:SetAttribute("SkinInk", color)
	if not obj:GetAttribute("SkinInkPinned") then
		obj:SetAttribute("SkinInkPinned", true)
		obj:GetPropertyChangedSignal("TextColor3"):Connect(function()
			local c = obj:GetAttribute("SkinInk")
			if c and obj.TextColor3 ~= c then obj.TextColor3 = c end
		end)
	end
end
local function unpin(o)
	o:SetAttribute("SkinInk", nil)
	local orig = o:GetAttribute("SkinInkOrig")
	if orig ~= nil then
		o.TextColor3 = orig -- the classic look gets its own word colour back (navy words stayed on the dark green plate after an Ice run)
		o:SetAttribute("SkinInkOrig", nil)
	end
end
function M.release(obj)
	if obj then
		unpin(obj)
		local kl = obj:FindFirstChild("KitLabel")
		if kl then unpin(kl) end
	end
end

-- ctx: skin, dim, panel, content, r (RunOverLayout rects), titleF, titleLabel, winBanner, factsPlate, factsF, patronsLabel, patronsF,
-- buttons = { list of TextButton }, moreList, hide = { objects hidden on this look }, rowsOf = function returning the ribbon rows
function M.apply(ctx)
	local skin, content, r = ctx.skin, ctx.content, ctx.r
	local P = skin.palette
	local W, H = r.panel.w, r.panel.h
	local out = Skins.OUTER
	for _, o in ipairs(ctx.hide or {}) do o.Visible = false end

	local back = layer(content, "SkinBack", "Frame", 19)
	back.BackgroundColor3 = rgb(P.panel)
	back.BackgroundTransparency = 0
	pos(back, 0, 0, W, H)
	corner(back, UDim.new(0, 10))
	back.Visible = true

	local frame = layer(content, "SkinFrame", "ImageLabel", 21)
	frame.BackgroundTransparency = 1
	frame.Image = skin.frame.image
	frame.ScaleType = Enum.ScaleType.Slice
	local F = skin.frame -- the measured border of the art; the centre is transparent, so stretching it shows nothing
	frame.SliceCenter = Rect.new(F.l, F.t, F.w - F.r, F.h - F.b)
	frame.SliceScale = (out + 20) / math.max(F.l, F.r, F.t, F.b) -- the widest side reaches 20 px into the panel margin, the rest is outside
	pos(frame, -out, -out, W + 2 * out, H + 2 * out)
	frame.Visible = true

	if skin.crest then
		local crest = layer(content, "SkinCrest", "ImageLabel", 27)
		crest.BackgroundTransparency = 1
		crest.Image = skin.crest
		crest.ImageColor3 = Color3.fromRGB(190, 225, 255)
		crest.ScaleType = Enum.ScaleType.Fit
		pos(crest, W / 2 - 30, -out - 14, 60, 60)
		crest.Visible = true
	else
		local old = content:FindFirstChild("SkinCrest") -- a cold set's snowflake must not stay on a warm set after a Card Set change
		if old then old.Visible = false end
	end

	local t = r.title
	ribbon(content, "SkinBanner", skin, t.x - 8, t.y, t.w + 16, t.h, 21)
	ctx.titleLabel.TextXAlignment = Enum.TextXAlignment.Center
	ctx.titleLabel.TextColor3 = rgb(P.text)
	ctx.titleLabel.Size = UDim2.new(1, -150, ctx.titleLabel.Size.Y.Scale, ctx.titleLabel.Size.Y.Offset)
	ctx.titleLabel.Position = UDim2.new(0, 75, 0, ctx.titleLabel.Position.Y.Offset)

	local plate = ctx.factsPlate
	plate.Visible = true
	plate.BackgroundColor3 = rgb(P.plate)
	plate.BackgroundTransparency = 0.04
	local ps = plate:FindFirstChildOfClass("UIStroke")
	if ps then ps.Color, ps.Thickness = rgb(P.trim), 2 end

	local pf = ctx.patronsF
	pf.BackgroundColor3 = rgb(P.inset)
	pf.BackgroundTransparency = 0.04
	stroke(pf, rgb(P.trim), 2)
	pf:FindFirstChildOfClass("UIStroke").Enabled = true
	if skin.crest then
		local wm = layer(pf, "Watermark", "ImageLabel", 21)
		wm.BackgroundTransparency = 1
		wm.Image = skin.crest
		wm.ImageColor3 = rgb(P.trim)
		wm.ImageTransparency = 0.88
		wm.ScaleType = Enum.ScaleType.Fit
		local s = math.min(pf.AbsoluteSize.X > 0 and r.patrons.w or 160, r.patrons.h, 150)
		wm.AnchorPoint = Vector2.new(0.5, 0.5)
		wm.Position = UDim2.fromScale(0.62, 0.5)
		wm.Size = UDim2.fromOffset(s, s)
		wm.Visible = true
	else
		local oldWm = pf:FindFirstChild("Watermark")
		if oldWm then oldWm.Visible = false end
	end

	-- ribbons behind the section headings: Patrons used, Night boons taken (the strip's own label)
	local pl = ctx.patronsLabel
	local ribW = math.min(r.patronsLabel.w, 250)
	ribbon(content, "SkinRibbonPatrons", skin, r.patronsLabel.x - 6, r.patronsLabel.y - 3, ribW + 12, r.patronsLabel.h + 6, 21)
	pl.Size = UDim2.fromOffset(ribW, r.patronsLabel.h)
	pl.TextXAlignment = Enum.TextXAlignment.Center
	pl.BackgroundTransparency = 1
	pl.TextColor3 = rgb(P.gold)
	local bl = content:FindFirstChild("BoonsLabel")
	local ribB = content:FindFirstChild("SkinRibbonBoons")
	local bi = content:FindFirstChild("SkinBoonInset")
	if r.boons and bl and bl.Visible then
		local bw = math.min(r.boonsLabel.w, 270)
		ribbon(content, "SkinRibbonBoons", skin, r.boonsLabel.x - 6, r.boonsLabel.y - 3, bw + 12, r.boonsLabel.h + 6, 21)
		bl.Size = UDim2.fromOffset(bw, r.boonsLabel.h)
		bl.TextXAlignment = Enum.TextXAlignment.Center
		bl.TextColor3 = rgb(P.gold)
		local ix, iy = r.boons.x - 8, r.boons.y - 4
		bi = layer(content, "SkinBoonInset", "Frame", 21)
		bi.BackgroundColor3 = rgb(P.inset)
		bi.BackgroundTransparency = 0.04
		pos(bi, ix, iy, r.boons.w + 16, r.boonName.y + r.boonName.h - r.boons.y + 8)
		corner(bi, UDim.new(0, 8))
		stroke(bi, rgb(P.trim), 2)
		bi.Visible = true
		local bn = content:FindFirstChild("BoonName")
		if bn then bn.TextColor3 = rgb(P.text) end
	else
		if ribB then ribB.Visible = false end
		if bi then bi.Visible = false end
	end

	-- section headings inside the facts column (New unlocks, Road taken): a ribbon behind the line, the words centred in gold
	for _, row in ipairs(ctx.rows or {}) do
		local rb = ribbon(ctx.factsF, "SkinRibbon_" .. row.name, skin, 0, row.y - 2, row.w + Skins.ICON_GUTTER, row.h + 4, 22)
		rb.ZIndex = 22
		row.label.ZIndex = 25 -- above the ribbon and its inset; the layout lift reads the base from this attribute
		row.label:SetAttribute("RunOverBaseZ", 25)
		row.label.TextXAlignment = Enum.TextXAlignment.Center
		row.label.Position = UDim2.fromOffset(Skins.ICON_GUTTER, row.y)
		row.label.Size = UDim2.fromOffset(row.w - 8, row.h)
		row.label.TextYAlignment = Enum.TextYAlignment.Center
		row.label.TextColor3 = rgb(P.gold)
	end

	-- unlock pills: warm bronze with cream words
	for _, d in ipairs(ctx.factsF:GetChildren()) do
		if d.Name:find("^UnlockPill") then
			d.BackgroundColor3 = rgb(P.pill)
			local word = d:FindFirstChild("Word")
			if word then word.TextColor3 = rgb(P.pillText) end
		end
	end

	-- icons on the secondary buttons, only where the plate is wide enough to keep the label clear
	for _, b in ipairs(ctx.moreList or {}) do
		local old = b:FindFirstChild("SkinIcon")
		if old then old:Destroy() end
		local kind = Skins.BUTTON_ICON[b.Name]
		if kind and b.Visible and b.Size.X.Offset >= 150 then
			local s = math.min(30, b.Size.Y.Offset - 14)
			local m = M.medallion(b, skin, kind, 12, math.floor((b.Size.Y.Offset - s) / 2), s, 5030)
			if m then m.Name = "SkinIcon" end
		end
	end

	-- plates carry their own picture: no flat stroke or inner rim around them; the Play Again words follow the plate (navy on a bright plate, cream on a dark one)
	for _, b in ipairs(ctx.buttons or {}) do
		for _, d in ipairs(b:GetChildren()) do
			if d:IsA("UIStroke") then d.Enabled = false end
			if d.Name == "InnerRim" then d.Visible = false end
		end
		if b == ctx.playAgain then
			-- the word colour comes from the plate this set really wears (Engine/TavernStyle.labelLook): navy on Ice's bright cyan plate, cream on the dark green ones
			local ink = Color3.fromRGB(8, 26, 54)
			local okL, look = pcall(function() return require(Engine:WaitForChild("TavernStyle")).labelLook("play", skin.id) end)
			if okL and type(look) == "table" and look.text then
				ink = look.dark and Color3.fromRGB(8, 26, 54) or Color3.fromRGB(look.text[1], look.text[2], look.text[3])
			end
			M.pin(b, ink)
			local kl = b:FindFirstChild("KitLabel")
			if kl then M.pin(kl, ink) kl.TextStrokeTransparency = 1 end
		end
	end

	M.sweep(ctx.dim)
end

-- Hides every plate picture that belongs to no visible button: a "<name>Paint" or "SetSkinPlate" image whose host is gone or hidden, or that sits
-- outside the Run Over panel (the ghost plates that floated below it)
-- The table's Play Hand / Discard row (GameRoot.Actions) stays parked hidden while the Run Over is up: its painted plates showed below the panel
local function parkActions(dim)
	local root = dim:FindFirstAncestor("GameRoot")
	local actions = root and root:FindFirstChild("Actions")
	if not (actions and actions:IsA("GuiObject")) then return end
	local function sync()
		local vis, parked = RunOverLayout.parkActions(dim.Visible, actions.Visible, actions:GetAttribute("RunOverParked"))
		actions:SetAttribute("RunOverParked", parked)
		actions.Visible = vis
	end
	if not dim:GetAttribute("ActionsParkWired") then
		dim:SetAttribute("ActionsParkWired", true)
		dim:GetPropertyChangedSignal("Visible"):Connect(sync)
	end
	sync()
end

function M.sweep(dim)
	pcall(parkActions, dim)
	local panel = dim:FindFirstChild("RunOverPanel")
	if not panel then return 0 end
	local hidden = 0
	local pp, ps = panel.AbsolutePosition, panel.AbsoluteSize
	for _, d in ipairs(dim:GetDescendants()) do
		if d:IsA("ImageLabel") and (d.Name:find("Paint$") or d.Name == "SetSkinPlate") then
			local host = d.Name == "SetSkinPlate" and d.Parent or (d.Parent and d.Parent:FindFirstChild((d.Name:gsub("Paint$", ""))))
			local orphan = not (host and host:IsA("GuiObject") and host.Visible)
			if not orphan and ps.X > 0 then
				local ap, as = d.AbsolutePosition, d.AbsoluteSize
				local slack = 6 * math.max(1, ps.X / math.max(1, panel.Size.X.Offset))
				orphan = ap.X < pp.X - slack or ap.Y < pp.Y - slack or ap.X + as.X > pp.X + ps.X + slack or ap.Y + as.Y > pp.Y + ps.Y + slack
			end
			if orphan and d.Visible then d.Visible = false hidden = hidden + 1 end
		end
	end
	return hidden
end

-- The table's own button plates (Play Hand, Discard) sit outside the Run Over screen and show through the scrim as stray plates under the
-- panel. While the screen is open every "<name>Paint" picture outside it is hidden; closing the screen puts back the ones this hid.
local tableHidden = {}
function M.hideTablePlates(dim)
	M.restoreTablePlates()
	local root = dim and dim.Parent
	if not root then return 0 end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("ImageLabel") and d.Name:find("Paint$") and d.Visible and not d:IsDescendantOf(dim) then
			d.Visible = false
			table.insert(tableHidden, d)
		end
	end
	return #tableHidden
end
function M.restoreTablePlates()
	for _, d in ipairs(tableHidden) do
		if d.Parent then
			local host = d.Parent:FindFirstChild((d.Name:gsub("Paint$", "")))
			d.Visible = host == nil or not host:IsA("GuiObject") or host.Visible
		end
	end
	tableHidden = {}
end

return M
