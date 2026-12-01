--[[
	Client/StrongboxRoom.lua
	The painted room behind one Strongbox page (Rewards, Daily, Quests, Season; art `strongbox_scenes`, geometry Engine/StrongboxSceneLayout).
	The room fills the whole window (one ImageLabel, ScaleType Crop, over a plain wall colour base so nothing flashes while it loads), the page's
	plain full-page dark backdrop is gone, and the page's panel sits ON the room's main prop: its rect is the prop's rect mapped through the same
	Crop transform the picture uses. The panel's gold chrome (ring, rim, brackets, Card Set plate, title band, drop shadow) is hidden and its
	fill becomes a dark plate (StrongboxSceneLayout.SCRIM) so the cards and words sit on the painted prop.

	StrongboxRoom.attach(backdrop, panel, tab, opts) -> room        tab = "rewards" | "daily" | "quests" | "season"
	  opts.centered  true when the panel's home is the centred AnchorPoint (0.5, 0.5) spot below the tab strip (Daily, Quests, Season); leaving
	                 the prop puts it back there. A panel with its own placement (Rewards) re-places itself.
	  opts.limit     the panel's UISizeConstraint (its MaxSize is lifted while the panel fills the prop, put back after)
	  opts.view      function(W, H) -> { image = {x,y,w,h}, panel = {x,y,w,h} } for a page that is drawn ON the picture with no panel of its own (Daily: tags
	                 on the hooks). The picture is then placed at `image` (never stretched: the rect keeps the picture's shape; the wall colour fills any
	                 rest) and the panel is the transparent container at `panel`; the room is always the attached look, never "fill".
	room.fit(W, H, want) -> rect or nil   Call it from the panel's own sizing code and before popIn. Returns the rect the panel now fills (prop
	                 mode: the panel's position and size are set, `want` = { w, h } is the page's own size for a natural page, which only moves);
	                 returns nil when the page keeps its own layout: the room is missing (nothing changes, the old look), or the window crops the
	                 prop too small (the room still shows behind the plain plate, dimmed).
	room.arm()       call when the page opens (before fit): until then fit does nothing, so no picture is built or loaded at startup
	room.fill(selfPlaced)  room visible behind the plain plate (a phone page); selfPlaced = the page has just placed its own panel, leave it
	room.hide()      the page's plain look again
	room.mode()      "prop", "fill" or nil
	Nothing here tweens: Calm mode and Reduce motion need nothing extra. The picture loads when the page first fits, never at startup.
]]

local Engine = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine")
local ContentArt = require(Engine:WaitForChild("ContentArt"))
local Layout = require(Engine:WaitForChild("StrongboxSceneLayout"))
local PanelLayout = require(Engine:WaitForChild("PanelLayout"))

local StrongboxRoom = {}

local WALL = Color3.fromRGB(32, 22, 15)
local CHROME = {
	InnerRim = true, CornerGem = true, BracketH = true, BracketV = true, CornerStud = true, SetTitleBand = true,
	SetSkinPlate = true, SetSkinBorder = true, SetSkinWash = true, SkinBack = true, SkinFrame = true, SkinCrest = true, SkinBanner = true,
}

local function setHidden(obj, hidden)
	if obj:IsA("UIStroke") or obj:IsA("UIGradient") then
		if hidden then
			if obj.Enabled then obj.Enabled = false obj:SetAttribute("SbOff", true) end
		elseif obj:GetAttribute("SbOff") then
			obj.Enabled = true obj:SetAttribute("SbOff", nil)
		end
	elseif obj:IsA("GuiObject") then
		if hidden then
			if obj.Visible then obj.Visible = false obj:SetAttribute("SbHid", true) end
		elseif obj:GetAttribute("SbHid") then
			obj.Visible = true obj:SetAttribute("SbHid", nil)
		end
	end
end

-- hide (or bring back) the page's plain chrome; the panel body becomes the dark plate while hidden
local function chrome(backdrop, panel, hidden, tab)
	if hidden then
		if panel:GetAttribute("SbTrans") == nil then panel:SetAttribute("SbTrans", panel.BackgroundTransparency) end
		panel.BackgroundTransparency = Layout.scrim(tab)
	elseif panel:GetAttribute("SbTrans") ~= nil then
		panel.BackgroundTransparency = panel:GetAttribute("SbTrans")
		panel:SetAttribute("SbTrans", nil)
	end
	for _, c in ipairs(panel:GetChildren()) do
		if c:IsA("UIStroke") or c:IsA("UIGradient") or (c:IsA("GuiObject") and CHROME[c.Name]) then setHidden(c, hidden) end
	end
	local shadow = backdrop:FindFirstChild("Shadow")
	if shadow then setHidden(shadow, hidden) end
end

function StrongboxRoom.attach(backdrop, panel, tab, opts)
	opts = opts or {}
	local def = Layout.TABS[tab]
	local room = {}
	local backdropTrans = backdrop.BackgroundTransparency
	local holder, picture, dim
	local current -- "prop" | "fill" | nil
	local armed = false
	local moved = false -- the panel was moved to a prop (so it is put back when it leaves)
	local limitHome = opts.limit and opts.limit.MaxSize or nil

	local function build(id)
		holder = Instance.new("Frame")
		holder.Name = "StrongboxRoom"
		holder.BackgroundColor3 = WALL
		holder.BorderSizePixel = 0
		holder.Size = UDim2.fromScale(1, 1)
		holder.ClipsDescendants = true
		holder.Active = false
		holder.ZIndex = backdrop.ZIndex
		holder.Visible = false
		holder.Parent = backdrop
		picture = Instance.new("ImageLabel")
		picture.Name = "Picture"
		picture.BackgroundTransparency = 1
		picture.Image = id
		picture.ScaleType = Enum.ScaleType.Crop
		picture.Size = UDim2.fromScale(1, 1)
		picture.Active = false
		picture.ZIndex = backdrop.ZIndex
		picture.Parent = holder
		dim = Instance.new("Frame")
		dim.Name = "Dim"
		dim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		dim.BackgroundTransparency = Layout.FILL_DIM
		dim.BorderSizePixel = 0
		dim.Size = UDim2.fromScale(1, 1)
		dim.Active = false
		dim.Visible = false
		dim.ZIndex = backdrop.ZIndex
		dim.Parent = holder
		pcall(ContentArt.preload, { { "strongbox_scenes", def.key } }, "strongbox room") -- this page only, when it opens
	end

	local function restoreLimit()
		if opts.limit and limitHome then opts.limit.MaxSize = limitHome end
	end

	local function putBack()
		if moved and opts.centered then
			panel.AnchorPoint = Vector2.new(0.5, 0.5)
			panel.Position = UDim2.new(0.5, 0, 0.5, PanelLayout.STRIP_NUDGE) -- below the strip, as PanelTabs leaves it
			panel:SetAttribute("TabShifted", true)
		end
		moved = false
		restoreLimit()
	end

	function room.hide()
		if holder then holder.Visible = false end
		backdrop.BackgroundTransparency = backdropTrans
		chrome(backdrop, panel, false, tab)
		putBack()
		current = nil
	end

	local function show(mode)
		holder.Visible = true
		dim.Visible = mode == "fill"
		backdrop.BackgroundTransparency = 1 -- the picture is the backdrop; popIn reads this as its target
		chrome(backdrop, panel, mode == "prop", tab)
		current = mode
	end

	function room.arm() armed = true end

	function room.fill(selfPlaced)
		if not (armed or backdrop.Visible) then return end
		local id = ContentArt.getImageId("strongbox_scenes", def.key)
		if not id then room.hide() return end
		if not holder then build(id) end
		show("fill")
		if selfPlaced then
			moved = false
			restoreLimit()
		else
			putBack()
		end
	end

	function room.fit(W, H, want)
		if not (armed or backdrop.Visible) then return nil end -- not opened yet: nothing is built or loaded
		local id = ContentArt.getImageId("strongbox_scenes", def.key)
		if not id then room.hide() return nil end
		if not holder then build(id) end
		if opts.view then
			local v = opts.view(W, H)
			show("prop")
			picture.AnchorPoint = Vector2.new(0, 0)
			picture.Position = UDim2.fromOffset(v.image.x, v.image.y)
			picture.Size = UDim2.fromOffset(v.image.w, v.image.h)
			panel.AnchorPoint = Vector2.new(0, 0)
			panel.Position = UDim2.fromOffset(v.panel.x, v.panel.y)
			panel.Size = UDim2.fromOffset(v.panel.w, v.panel.h)
			panel:SetAttribute("TabShifted", true)
			moved = true
			return v.panel
		end
		local placed = Layout.place(tab, W, H, want)
		if not placed or placed.mode ~= "prop" then
			show("fill")
			putBack()
			return nil
		end
		show("prop")
		local r = placed.rect
		if def.natural then -- the page keeps its own size (and UIScale): only its centre moves onto the prop
			panel.AnchorPoint = Vector2.new(0.5, 0.5)
			panel.Position = UDim2.fromOffset(r.x + r.w / 2, r.y + r.h / 2)
		else
			panel.AnchorPoint = Vector2.new(0, 0)
			panel.Position = UDim2.fromOffset(r.x, r.y)
			panel.Size = UDim2.fromOffset(r.w, r.h)
			if opts.limit then opts.limit.MaxSize = Vector2.new(math.max(r.w, limitHome and limitHome.X or 0), math.max(r.h, limitHome and limitHome.Y or 0)) end
		end
		panel:SetAttribute("TabShifted", true) -- the strip never nudges a panel the room placed
		moved = true
		return r
	end

	function room.mode() return current end

	return room
end

return StrongboxRoom
