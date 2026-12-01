--[[
	Client/TomeHeaderPlate.lua
	Draws the shared Tome page header (Engine/TomeHeader): a dark wood plate behind the page title and one behind its info line, with the
	text inset by 16 px. The plates sit under the labels (lower ZIndex), outside any UIListLayout parent, and follow the panel size.

	TomeHeaderPlate.attach(panel, pageId, titleLabel, subLabel) -> { relayout = fn, plates = { title, sub } }
	The labels keep their own Text, Font and colour; this only places them and draws the plates.
]]

local TextService = game:GetService("TextService")
local TomeHeader = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("TomeHeader"))

local M = {}

local function plate(panel, name, z)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = Color3.fromRGB(TomeHeader.PLATE[1], TomeHeader.PLATE[2], TomeHeader.PLATE[3])
	f.BackgroundTransparency = TomeHeader.PLATE_ALPHA
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = z
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = f
	local s = Instance.new("UIStroke")
	s.Color = Color3.fromRGB(176, 132, 48)
	s.Thickness = 1
	s.Parent = f
	f.Parent = panel
	return f
end

-- width of a label's text on one line (the plate hugs it)
local function textWidth(label)
	local ok, v = pcall(function() return TextService:GetTextSize(label.Text, label.TextSize, label.Font, Vector2.new(10000, 1000)).X end)
	return ok and v or 0
end

local function put(frame, r)
	frame.Position, frame.Size = UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
end

function M.attach(panel, pageId, titleLabel, subLabel, opts)
	local page = TomeHeader.page(pageId) or (opts and opts.page) -- a page outside the shared table (Flair) passes its own inks
	if not page then return nil end
	local z = math.min(titleLabel.ZIndex, subLabel and subLabel.ZIndex or titleLabel.ZIndex) - 1
	local out = { plates = {} }
	out.plates.title = plate(panel, "TomeTitlePlate", z)
	if subLabel and not (opts and opts.single) then out.plates.sub = plate(panel, "TomeSubPlate", z) end -- single: ONE plate holds both lines
	if opts and opts.single then -- one plate, one carved edge: no flat gold line of its own
		local st = out.plates.title:FindFirstChildOfClass("UIStroke")
		if st then st.Enabled = false end
	end
	-- the same carved wood plate the Menu's name board and the Collection use; the flat fill stays as the fallback until it loads
	pcall(function()
		local Kit = require(script.Parent.TavernKit)
		for _, pl in pairs(out.plates) do Kit.painted(pl, "wood_plate") end
	end)
	titleLabel.TextColor3 = Color3.fromRGB(page.titleInk[1], page.titleInk[2], page.titleInk[3])
	if not (opts and opts.hug) then titleLabel.TextXAlignment = Enum.TextXAlignment.Center end
	titleLabel.TextSize = math.max(titleLabel.TextSize, TomeHeader.MIN_TEXT)
	if subLabel then
		subLabel.TextColor3 = Color3.fromRGB(page.subInk[1], page.subInk[2], page.subInk[3])
		subLabel.TextSize = math.max(subLabel.TextSize, TomeHeader.MIN_TEXT)
		if not (opts and opts.hug) then subLabel.TextXAlignment = Enum.TextXAlignment.Center end
	end
	-- the equipped Card Set's plate fill, accent edge and cream ink at 7:1 (CosmeticSets.hintStyleOf); classic keeps the page colours above
	pcall(function()
		local HintSkin = require(script.Parent.HintSkin)
		local plateFill = Color3.fromRGB(TomeHeader.PLATE[1], TomeHeader.PLATE[2], TomeHeader.PLATE[3])
		local edge = Color3.fromRGB(176, 132, 48)
		HintSkin.bind(out.plates.title, out.plates.title:FindFirstChildOfClass("UIStroke"), { titleLabel },
			{ plate = plateFill, edge = edge, ink = Color3.fromRGB(page.titleInk[1], page.titleInk[2], page.titleInk[3]) })
		if subLabel and out.plates.sub then
			HintSkin.bind(out.plates.sub, out.plates.sub:FindFirstChildOfClass("UIStroke"), { subLabel },
				{ plate = plateFill, edge = edge, ink = Color3.fromRGB(page.subInk[1], page.subInk[2], page.subInk[3]) })
		end
	end)
	local hug = opts and opts.hug -- the page places both labels itself: each plate wraps its label's words (padded), never the whole row
	local follow = opts and opts.follow -- the page places the title itself: the plate wraps the label, padded, clamped to the panel
	function out.relayout()
		local sz = panel.AbsoluteSize
		if sz.X < 100 then return end
		if follow then
			local o = titleLabel.AbsolutePosition - panel.AbsolutePosition
			local x0 = math.max(TomeHeader.SIDE, o.X - TomeHeader.PAD)
			local x1 = math.min(sz.X - TomeHeader.SIDE - 36, o.X + titleLabel.AbsoluteSize.X + TomeHeader.PAD) -- the round close X sits over the right end, so the plate stops 36 px short on both sides
			x0 = math.max(x0, TomeHeader.SIDE + 36)
			put(out.plates.title, { x = x0, y = o.Y - 2, w = math.max(0, x1 - x0), h = titleLabel.AbsoluteSize.Y + 4 })
			return
		end
		if hug then
			local function wrap(pl, lab)
				if not lab or not pl then return end
				local o = lab.AbsolutePosition - panel.AbsolutePosition
				local lw = lab.AbsoluteSize.X
				local tw = math.min(textWidth(lab), lw)
				local pw = math.min(lab.AbsoluteSize.X + 2 * TomeHeader.PAD, math.max(TomeHeader.MIN_PLATE_W, tw + 2 * TomeHeader.PAD))
				local x = o.X - TomeHeader.PAD
				if lab.TextXAlignment == Enum.TextXAlignment.Center then x = o.X + (lw - pw) / 2 + 0 end
				x = math.max(4, math.min(x, sz.X - 4 - pw))
				put(pl, { x = math.floor(x), y = math.floor(o.Y - 1), w = math.ceil(pw), h = lab.AbsoluteSize.Y + 2 })
			end
			if opts.single and subLabel then
				local o1, o2 = titleLabel.AbsolutePosition - panel.AbsolutePosition, subLabel.AbsolutePosition - panel.AbsolutePosition
				local tw = math.max(math.min(textWidth(titleLabel), titleLabel.AbsoluteSize.X), math.min(textWidth(subLabel), subLabel.AbsoluteSize.X))
				local padX = opts.pad or TomeHeader.PAD -- a page may ask for a wider inner pad so the words clear the carved border (Flair: 22 px)
				local x = math.max(4, math.min(o1.X, o2.X) - padX)
				local w = math.min(sz.X - 8 - x, math.max(TomeHeader.MIN_PLATE_W, tw + 2 * padX))
				local y0 = math.min(o1.Y, o2.Y) - 3
				local y1 = math.max(o1.Y + titleLabel.AbsoluteSize.Y, o2.Y + subLabel.AbsoluteSize.Y) + 3
				put(out.plates.title, { x = math.floor(x), y = math.floor(y0), w = math.ceil(w), h = math.ceil(y1 - y0) })
				return
			end
			wrap(out.plates.title, titleLabel)
			wrap(out.plates.sub, subLabel)
			return
		end
		local L = TomeHeader.layout(sz.X, sz.Y, subLabel ~= nil)
		if true then -- every size (phone and tablet showed it): the round close X sits over the plates' right end, so both plates give up the same 36 px each side
			local inset = 36
			for _, r in ipairs({ L.title, L.sub }) do r.x, r.w = r.x + inset, math.max(0, r.w - 2 * inset) end
		end
		-- each plate hugs its own text and sits centred (a full-width bar over the painted room read as a separate flat strip)
		local tr = TomeHeader.fitPlate(L.title, textWidth(titleLabel))
		put(out.plates.title, tr)
		put(titleLabel, TomeHeader.textRect(tr))
		if subLabel and L.sub then
			local sr = TomeHeader.fitPlate(L.sub, textWidth(subLabel))
			put(out.plates.sub, sr)
			put(subLabel, TomeHeader.textRect(sr))
		end
	end
	panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(out.relayout)
	if follow or hug then titleLabel:GetPropertyChangedSignal("AbsoluteSize"):Connect(out.relayout) end
	if hug then
		titleLabel:GetPropertyChangedSignal("AbsolutePosition"):Connect(out.relayout)
		if subLabel then
			subLabel:GetPropertyChangedSignal("AbsoluteSize"):Connect(out.relayout)
			subLabel:GetPropertyChangedSignal("AbsolutePosition"):Connect(out.relayout)
		end
	end
	titleLabel:GetPropertyChangedSignal("Text"):Connect(out.relayout)
	if subLabel then subLabel:GetPropertyChangedSignal("Text"):Connect(out.relayout) end
	out.relayout()
	return out
end

return M
