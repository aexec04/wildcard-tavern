--[[
	Client/GuideDecor.lua
	The tavern-noticeboard dressing of the How to Play guide (Client/HowToPlay draws the content, this draws the pieces):
	parchment cards with a soft shadow and thick gold corner trim, wax-seal step badges, a bold gold arrow, a ribbon title
	over an illustrated scene banner, the "Best when" tip tag, page dots and the two small motions (page turn, After glow).
	Geometry always comes from Shared/Engine/GuideLayout; nothing here decides a size.

	A UIStroke on a TextButton draws nothing, so every outlined piece here is a Frame (buttons wear a Frame "Face" child).
	Motion: every duration goes through Engine/GameSpeed (guideTurn, guideGlow); Calm mode / Reduce motion returns 0 and
	nothing moves.
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local ContentArt = require(Engine:WaitForChild("ContentArt"))
local GameSpeed = require(Engine:WaitForChild("GameSpeed"))
local GuideLayout = require(Engine:WaitForChild("GuideLayout"))

local M = {}

M.GOLD = Color3.fromRGB(255, 214, 130)
M.BRASS = Color3.fromRGB(214, 172, 88)
M.PARCH = Color3.fromRGB(240, 226, 196)
M.PARCH_DARK = Color3.fromRGB(222, 202, 164)
M.INK = Color3.fromRGB(58, 40, 24) -- body text on parchment (about 11:1)
M.NAME = Color3.fromRGB(128, 58, 24) -- names on parchment (about 6:1)
M.WAX = Color3.fromRGB(158, 42, 38)
M.PLANK = Color3.fromRGB(96, 64, 34)

-- Painted art a topic wears when guide_picks has none: (tab, key). The emoji comes from Engine/GuideLayout.topicEmoji (every topic has one).
M.TOPIC_ART = { basics = { "tutorial_icons", "select_cards" }, counter = { "tutorial_icons", "shop" } }

-- The medallion picture for a topic: guide_picks "topic_<id>" first, then the older painted icon, else nil (the emoji shows).
function M.topicArtId(topicId)
	local id = ContentArt.getImageId("guide_picks", "topic_" .. topicId)
	if id then return id end
	local spec = M.TOPIC_ART[topicId]
	return spec and ContentArt.getImageId(spec[1], spec[2]) or nil
end

local function corner(i, r) local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r); c.Parent = i; return c end

local function frame(parent, x, y, w, h, color, z, name)
	local f = Instance.new("Frame")
	if name then f.Name = name end
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	if color then f.BackgroundColor3 = color else f.BackgroundTransparency = 1 end
	f.BorderSizePixel = 0
	f.ZIndex = z
	f.Parent = parent
	return f
end

local function stroke(i, color, th, tr)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = th
	s.Transparency = tr or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = i
	return s
end

local function label(parent, x, y, w, h, text, size, color, z, name)
	local l = Instance.new("TextLabel")
	if name then l.Name = name end
	l.Position = UDim2.fromOffset(x, y)
	l.Size = UDim2.fromOffset(w, h)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextSize = size
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Center
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.Text = text
	l.ZIndex = z
	l.Parent = parent
	return l
end

-- Parchment card with a soft shadow sibling (z - 1... z) and gold trim: a stroke plus an L of gold in every corner.
function M.parchment(parent, rect, name, z)
	local sh = frame(parent, rect.x + 1, rect.y + 4, rect.w, rect.h, Color3.fromRGB(0, 0, 0), z, "CardShadow")
	sh.BackgroundTransparency = 0.72
	corner(sh, 10)
	local f = frame(parent, rect.x, rect.y, rect.w, rect.h, M.PARCH, z + 1, name or "ParchmentCard")
	corner(f, 10)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(Color3.fromRGB(248, 236, 210), M.PARCH_DARK)
	g.Parent = f
	stroke(f, M.BRASS, 2)
	local len, th = 16, 3
	for _, c in ipairs({ { 4, 4, 1, 1 }, { rect.w - 4, 4, -1, 1 }, { 4, rect.h - 4, 1, -1 }, { rect.w - 4, rect.h - 4, -1, -1 } }) do
		local x, y, dx, dy = c[1], c[2], c[3], c[4]
		frame(f, dx > 0 and x or x - len, dy > 0 and y or y - th, len, th, M.BRASS, z + 2, "TrimH")
		frame(f, dx > 0 and x or x - th, dy > 0 and y or y - len, th, len, M.BRASS, z + 2, "TrimV")
	end
	return f
end

-- Numbered wax seal (a red disc with a lighter ring and the step number).
function M.seal(parent, rect, n, z)
	local s = frame(parent, rect.x, rect.y, rect.w, rect.h, M.WAX, z, "WaxSeal")
	corner(s, rect.w)
	stroke(s, Color3.fromRGB(214, 92, 76), 2)
	local l = label(s, 0, 0, rect.w, rect.h, tostring(n), GuideLayout.MIN_TEXT, Color3.fromRGB(255, 240, 220), z + 1, "SealNumber")
	l.TextWrapped = false
	return s
end

-- Bold gold arrow: a shaft and a head, dark edged so it reads on parchment.
function M.arrow(parent, rect, z)
	local midY = rect.y + math.floor(rect.h / 2)
	local shaft = frame(parent, rect.x + 1, midY - 4, rect.w - 13, 8, M.GOLD, z, "ArrowShaft")
	corner(shaft, 4)
	stroke(shaft, Color3.fromRGB(120, 78, 30), 1.5)
	local head = label(parent, rect.x + rect.w - 20, midY - 14, 22, 28, "▶", 26, M.GOLD, z, "Arrow")
	head.TextWrapped = false
	head.TextStrokeColor3 = Color3.fromRGB(120, 78, 30)
	head.TextStrokeTransparency = 0.1
	return head
end

function M.sparkle(parent, x, y, z)
	local l = label(parent, x, y, 20, 20, "✦", 20, Color3.fromRGB(255, 232, 140), z, "Sparkle")
	l.TextWrapped = false
	l.TextStrokeColor3 = Color3.fromRGB(150, 100, 30)
	l.TextStrokeTransparency = 0.3
	return l
end

-- Tip ribbon: a gold tag with a lightbulb and up to two short rows, each a dark WHEN / WITH chip and one line of text.
-- Geometry comes from GuideLayout.tipGeom(it, rect.w, withBestWith); rect.h is that geometry's height.
function M.tipTag(parent, rect, it, withBestWith, z)
	local g = GuideLayout.tipGeom(it, rect.w, withBestWith)
	local t = frame(parent, rect.x, rect.y, rect.w, rect.h, Color3.fromRGB(236, 200, 120), z, "TipTag")
	corner(t, 8)
	stroke(t, Color3.fromRGB(150, 100, 40), 2)
	if not g.bulb then return t end
	label(t, g.bulb.x, g.bulb.y, g.bulb.w, g.bulb.h, "💡", 20, M.INK, z + 1, "Bulb").TextWrapped = false
	for _, r in ipairs(g.rows) do
		local chip = frame(t, r.badge.x, r.badge.y, r.badge.w, r.badge.h, Color3.fromRGB(88, 56, 26), z + 1, "Tip" .. r.tag)
		corner(chip, 6)
		local cl = label(chip, 0, 0, r.badge.w, r.badge.h, r.tag, GuideLayout.MIN_TEXT, M.GOLD, z + 2, "TipLabel")
		cl.TextWrapped = false
		local l = label(t, r.textRect.x, r.textRect.y, r.textRect.w, r.textRect.h, r.text, GuideLayout.MIN_TEXT, M.INK, z + 1, "TipText")
		l.Font = Enum.Font.Gotham
		l.TextWrapped = true
		l.TextTruncate = Enum.TextTruncate.AtEnd
		l.TextXAlignment = Enum.TextXAlignment.Left
	end
	return t
end

-- Parchment title ribbon with two folded tails.
function M.ribbon(parent, rect, text, z, size)
	local holder = frame(parent, rect.x, rect.y, rect.w, rect.h, nil, z, "GuideRibbon")
	for _, x in ipairs({ -6, rect.w - 10 }) do
		local tail = frame(holder, x, 6, 16, rect.h - 4, M.WAX, z, "RibbonTail")
		corner(tail, 3)
	end
	local body = frame(holder, 0, 0, rect.w, rect.h, M.PARCH, z + 1, "RibbonBody")
	corner(body, 6)
	stroke(body, M.BRASS, 2)
	local l = label(body, 0, 0, rect.w, rect.h, text, size or 20, M.NAME, z + 2, "RibbonText")
	l.TextTruncate = Enum.TextTruncate.AtEnd
	return holder
end

function M.dots(parent, rect, n, cur, z)
	local holder = frame(parent, rect.x, rect.y, rect.w, rect.h, nil, z, "GuideDots")
	for i = 1, n do
		local d = frame(holder, (i - 1) * (GuideLayout.DOT + GuideLayout.DOT_GAP), 0, GuideLayout.DOT, GuideLayout.DOT, i == cur and M.GOLD or Color3.fromRGB(120, 96, 66), z, "Dot" .. i)
		corner(d, GuideLayout.DOT)
		if i == cur then stroke(d, Color3.fromRGB(120, 78, 30), 1.5) end
	end
	return holder
end

-- Round parchment medallion with a brass ring: the topic's painted picture when there is one, else its emoji.
function M.medallion(parent, rect, topicId, z)
	local m = frame(parent, rect.x, rect.y, rect.w, rect.h, M.PARCH, z, "Medallion")
	corner(m, rect.w)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(Color3.fromRGB(250, 240, 214), M.PARCH_DARK)
	g.Parent = m
	stroke(m, M.BRASS, 4)
	local ic = label(m, 0, 0, rect.w, rect.h, GuideLayout.topicEmoji(topicId), math.floor(rect.h * 0.6), M.INK, z + 1, "Icon")
	ic.TextWrapped = false
	local artId = M.topicArtId(topicId)
	if artId then
		local img = Instance.new("ImageLabel")
		img.Size = UDim2.new(1, -8, 1, -8)
		img.Position = UDim2.fromOffset(4, 4)
		img.BackgroundTransparency = 1
		img.Image = artId
		img.ScaleType = Enum.ScaleType.Fit
		img.ZIndex = z + 2
		img.Parent = m
		corner(img, rect.w)
		local function sync() if img.IsLoaded then ic.Visible = false end end
		img:GetPropertyChangedSignal("IsLoaded"):Connect(sync)
		sync()
	end
	return m
end

-- A soft lantern glow: stacked faint gold discs (a UIGradient is linear only, so the falloff is built from rings).
local function glow(parent, cx, cy, r, z, name)
	local holder = frame(parent, 0, 0, 1, 1, nil, z, name or "Glow")
	for i = 1, 6 do
		local rr = math.floor(r * (1 - (i - 1) / 7))
		local d = frame(holder, cx - rr, cy - rr, rr * 2, rr * 2, Color3.fromRGB(255, 196, 96), z, "GlowRing")
		d.BackgroundTransparency = 0.93
		corner(d, rr * 2)
	end
	return holder
end

-- The hero banner: a rich warm gradient with a vignette, lantern glows and a LARGE topic medallion on the left (the title ribbon
-- is drawn over it by HowToPlay). With a guide_scenes painting it shows the middle band of the picture, a dark gradient under the
-- title keeping the ribbon and medallion readable. Returns { frame = Frame, set = function(topicId) }.
function M.banner(parent, rect, z)
	local f = frame(parent, rect.x, rect.y, rect.w, rect.h, Color3.fromRGB(110, 72, 38), z, "GuideBanner")
	f.ClipsDescendants = true
	corner(f, 10)
	stroke(f, M.BRASS, 3)
	local g = Instance.new("UIGradient")
	g.Rotation = 20
	g.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(176, 112, 48)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(122, 74, 36)), ColorSequenceKeypoint.new(1, Color3.fromRGB(62, 38, 22)) })
	g.Parent = f
	-- lantern-glow highlights (behind the medallion and toward the right), plus hanging lamps
	local lights = frame(f, 0, 0, rect.w, rect.h, nil, z + 1, "Lanterns")
	local medal = GuideLayout.bannerMedal(rect)
	glow(lights, medal.x - rect.x + math.floor(medal.w / 2), math.floor(rect.h / 2), math.floor(rect.h * 0.85), z + 1, "MedalGlow")
	for i, fx in ipairs({ 0.58, 0.8, 0.95 }) do
		local lx = math.floor(rect.w * fx)
		local ly = math.floor(rect.h * (0.16 + 0.07 * (i % 2)))
		frame(lights, lx - 1, 0, 2, ly, Color3.fromRGB(40, 26, 14), z + 1, "LampCord")
		glow(lights, lx, ly + 7, math.floor(rect.h * 0.55), z + 1, "LampGlow")
		local lamp = frame(lights, lx - 7, ly, 14, 16, Color3.fromRGB(255, 214, 120), z + 2, "Lamp")
		corner(lamp, 5)
	end
	local img = Instance.new("ImageLabel")
	img.Name = "SceneArt"
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = 1
	img.ScaleType = Enum.ScaleType.Crop
	img.ImageRectOffset = Vector2.new(0, 205) -- the scene is the middle 0.2 to 0.8 of the picture
	img.ImageRectSize = Vector2.new(1536, 614)
	img.ZIndex = z + 3
	img.Visible = false
	img.Parent = f
	-- dark gradient under the title (left to right), so cream and parchment pieces read on a bright painting too
	local shade = frame(f, 0, 0, rect.w, rect.h, Color3.fromRGB(14, 8, 3), z + 4, "TitleShade")
	local sg = Instance.new("UIGradient")
	sg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.6, 0.55), NumberSequenceKeypoint.new(1, 1) })
	sg.Parent = shade
	for _, rot in ipairs({ 0, 90 }) do -- vignette: dark edges, clear centre
		local v = frame(f, 0, 0, rect.w, rect.h, Color3.fromRGB(10, 6, 2), z + 4, "Vignette")
		local vg = Instance.new("UIGradient")
		vg.Rotation = rot
		vg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.25, 1), NumberSequenceKeypoint.new(0.75, 1), NumberSequenceKeypoint.new(1, 0.3) })
		vg.Parent = v
	end
	local out = { frame = f }
	local medalFrame
	function out.set(topicId)
		local id = ContentArt.getImageId("guide_scenes", topicId)
		img.Visible = id ~= nil
		if id then img.Image = id end
		lights.Visible = id == nil
		if medalFrame then medalFrame:Destroy() end
		medalFrame = M.medallion(f, { x = medal.x - rect.x, y = medal.y - rect.y, w = medal.w, h = medal.h }, topicId, z + 6)
	end
	return out
end

-- Topic plaque: the button is the whole tile (44+ px tap target); the look is a Frame "Face" inside it.
function M.plaque(parent, tile, topicId, name, z)
	local b = Instance.new("TextButton")
	b.Name = "Topic_" .. topicId
	b.Size = UDim2.fromOffset(tile.w, tile.h)
	b.BackgroundTransparency = 1
	b.AutoButtonColor = false
	b.Text = ""
	b.ZIndex = z
	b.Parent = parent
	local glow = frame(b, 0, 0, tile.w, tile.h, M.GOLD, z, "Glow")
	corner(glow, 12)
	glow.BackgroundTransparency = 1
	local face = frame(b, 3, 3, tile.w - 6, tile.h - 6, M.PLANK, z + 1, "Face")
	corner(face, 9)
	local fg = Instance.new("UIGradient")
	fg.Rotation = 90
	fg.Color = ColorSequence.new(Color3.fromRGB(120, 82, 44), Color3.fromRGB(80, 52, 28))
	fg.Parent = face
	local fs = stroke(face, Color3.fromRGB(60, 38, 20), 2)
	local medal = frame(face, tile.icon.x - 3, tile.icon.y - 3, tile.icon.w, tile.icon.h, M.PARCH, z + 2, "Medallion")
	corner(medal, tile.icon.w)
	local ic = label(medal, 0, 0, tile.icon.w, tile.icon.h, GuideLayout.topicEmoji(topicId), math.floor(tile.icon.h * 0.62), M.INK, z + 3, "Icon")
	ic.TextWrapped = false
	local artId = M.topicArtId(topicId)
	if artId then
		local img = Instance.new("ImageLabel")
		img.Size = UDim2.new(1, -4, 1, -4)
		img.Position = UDim2.fromOffset(2, 2)
		img.BackgroundTransparency = 1
		img.Image = artId
		img.ScaleType = Enum.ScaleType.Fit
		img.ZIndex = z + 4
		img.Parent = medal
		local function sync() if img.IsLoaded then ic.Visible = false end end
		img:GetPropertyChangedSignal("IsLoaded"):Connect(sync)
		sync()
	end
	local l = label(face, tile.label.x - 3, 0, tile.label.w, tile.h - 6, name, GuideLayout.MIN_TEXT, Color3.fromRGB(250, 240, 220), z + 2, "Label")
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextWrapped = true
	local pin = frame(face, tile.w - 6 - 16, 3, 10, 10, M.WAX, z + 3, "Pin") -- the red pin of the chosen tag
	corner(pin, 10)
	pin.Visible = false
	b:SetAttribute("Active", false)
	return b
end

function M.paintPlaque(btn, active)
	local fc, lb, gl, pn = btn:FindFirstChild("Face"), nil, btn:FindFirstChild("Glow"), nil
	if not fc then return end
	lb, pn = fc:FindFirstChild("Label"), fc:FindFirstChild("Pin")
	fc.BackgroundColor3 = active and M.PARCH or M.PLANK
	local g2 = fc:FindFirstChildOfClass("UIGradient")
	if g2 then g2.Enabled = not active end
	local s2 = fc:FindFirstChildOfClass("UIStroke")
	if s2 then s2.Color = active and M.GOLD or Color3.fromRGB(60, 38, 20); s2.Thickness = active and 3 or 2 end
	if lb then lb.TextColor3 = active and M.NAME or Color3.fromRGB(250, 240, 220) end
	if gl then gl.BackgroundTransparency = active and 0.45 or 1 end
	if pn then pn.Visible = active end
	btn:SetAttribute("Active", active)
end

-- ===== motion =====
local function settings()
	local ok, cs = pcall(function() return require(script.Parent.ClientSettings) end)
	if not ok then return false, true end
	local fast = cs.get("animSpeed") == "fast"
	local calm = cs.get("reduceShake") == true or cs.get("reduceMotion") == true
	return fast, calm
end

local pageToken = 0
-- Slide (16 px) and fade a CanvasGroup page in at `base` in 0.18 s; nothing in Calm mode.
function M.pageTurn(page, base)
	pageToken = pageToken + 1
	local mine = pageToken
	local fast, calm = settings()
	local d = GameSpeed.timing("guideTurn", fast, calm)
	page.Position = base
	page.GroupTransparency = 0
	if not d or d <= 0 then return false end
	page.Position = base + UDim2.fromOffset(16, 0)
	page.GroupTransparency = 1
	local info = TweenInfo.new(d, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(page, info, { Position = base, GroupTransparency = 0 }):Play()
	task.delay(d + 0.05, function() if mine == pageToken and page.Parent then page.Position = base; page.GroupTransparency = 0 end end)
	return true
end

-- One soft glow behind an After card, fading out. Returns false (and draws nothing) in Calm mode.
function M.afterGlow(parent, rect, z)
	local fast, calm = settings()
	local d = GameSpeed.timing("guideGlow", fast, calm)
	if not d or d <= 0 then return nil end
	local g = frame(parent, rect.x - 6, rect.y - 6, rect.w + 12, rect.h + 12, M.GOLD, z, "AfterGlow")
	corner(g, 12)
	g.BackgroundTransparency = 0.35
	TweenService:Create(g, TweenInfo.new(d, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
	return g
end

return M
