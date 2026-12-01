--[[
	Client/Wordmark.lua
	The Menu title: the game name only, no tagline. Code-drawn by default (muted gold gradient text with a dark outline and a
	small drawn diamond flourish on each side); when Engine/LogoArt.lua has a logo_wordmark id the painted wordmark replaces
	the lettering automatically (the label keeps its name and size so MenuTitleHider and the parallax keep working).

	Wordmark.build(parent, opts) -> { shadow = TextLabel, title = TextLabel, painted = bool }
	  opts = { name = string?, imageId = number|string|nil, zIndex = number? }
	Rules (calm direction): Color-only gradient (never Transparency), no flicker, no glow.
]]

local GameName = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("GameName"))
local ImageSpace = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ImageSpace"))
local AssetId =require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("AssetId"))

local Wordmark = {}

-- Chosen to read well on a dark wall at 1920x1080 and on a phone. Swap here if Studio shows a better one
-- (Almendra and IMFellEnglishSC are the other candidates).
Wordmark.FONT = Enum.Font.Fondamento
Wordmark.TEXT_SIZE = 56
Wordmark.GLYPH_TOP, Wordmark.GLYPH_H = 12, 75 -- painted lettering: glyph top at screen y12, glyphs 75 px tall at 1920 wide
Wordmark.CROP = { x = 62, y = 425, w = 1426, h = 203 } -- the lettering's exact box in the 1536x1024 picture (alpha bounds), no padding
Wordmark.WIDTH_FRAC = 0.275 -- glyph width as a share of the screen width: 528 px at 1920, never above 31 percent
Wordmark.MIN_WIDTH = 240 -- smallest painted title width on phones, in pixels
Wordmark.TOP = 4 -- the title label starts 4 px from the top (was 20, which put its lower half over the night window)

local GOLD_TOP = Color3.fromRGB(236, 205, 134)
local GOLD_BOTTOM = Color3.fromRGB(184, 146, 80)
local OUTLINE = Color3.fromRGB(46, 30, 14)

local function baseLabel(name, z)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Size = UDim2.new(1, 0, 0, 80)
	label.BackgroundTransparency = 1
	label.Font = Wordmark.FONT
	label.TextSize = Wordmark.TEXT_SIZE
	label.TextTransparency = 0
	label.TextStrokeTransparency = 1
	label.Active = false
	label.ZIndex = z
	return label
end

local function flourish(parent, side, z)
	-- a small gilded diamond (rotated square) with a thin dark rim; a child of the title so it hides with it
	local gem = Instance.new("Frame")
	gem.Name = "Flourish" .. side
	gem.AnchorPoint = Vector2.new(0.5, 0.5)
	gem.Size = UDim2.fromOffset(14, 14)
	gem.Rotation = 45
	gem.BackgroundColor3 = GOLD_BOTTOM
	gem.BorderSizePixel = 0
	gem.ZIndex = z
	local stroke = Instance.new("UIStroke")
	stroke.Color = OUTLINE
	stroke.Thickness = 1.5
	stroke.Parent = gem
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(6, 6)
	dot.BackgroundColor3 = GOLD_TOP
	dot.BorderSizePixel = 0
	dot.ZIndex = z
	dot.Parent = gem
	gem.Parent = parent
	return gem
end

-- Pixel size of the painted glyph box for a screen width: width is WIDTH_FRAC of it, height follows the crop's aspect.
function Wordmark.glyphSize(screenW)
	local c = Wordmark.CROP
	local w = math.max(1, math.floor(screenW * Wordmark.WIDTH_FRAC + 0.5))
	-- phones: 27.5 percent of 390 px is a 107 px title nobody can read, so keep at least 240 px (never above 86 percent of the screen)
	w = math.max(w, math.min(math.floor(screenW * 0.86), Wordmark.MIN_WIDTH))
	return w, math.max(1, math.floor(w * c.h / c.w + 0.5))
end

local function screenWidth(node)
	local gui = node and node:FindFirstAncestorOfClass("ScreenGui")
	if gui and gui.AbsoluteSize.X > 0 then return gui.AbsoluteSize.X end
	local cam = workspace.CurrentCamera
	if cam and cam.ViewportSize.X > 0 then return cam.ViewportSize.X end
	if node and node.AbsoluteSize.X > 0 then return node.AbsoluteSize.X end
	return 1920
end

function Wordmark.build(parent, opts)
	opts = opts or {}
	local z = opts.zIndex or 11
	local name = GameName.NAME
	local painted = opts.imageId ~= nil and tostring(opts.imageId) ~= ""

	local shadow = baseLabel("MenuTitleShadow", z - 1)
	shadow.Position = UDim2.new(0, 3, 0, Wordmark.TOP + 3)
	shadow.TextColor3 = Color3.fromRGB(0, 0, 0)
	shadow.TextTransparency = 0.75
	shadow.Text = painted and "" or name
	shadow.Parent = parent

	local title = baseLabel("MenuTitle", z)
	title.Position = UDim2.new(0, 0, 0, Wordmark.TOP)
	title.Parent = parent

	if painted then
		title.Text = ""
		local image = Instance.new("ImageLabel")
		image.Name = "WordmarkImage"
		-- the crop is the glyph box itself, so the image rect is the glyph rect: width is a share of the screen, height follows
		-- the picture's aspect (never stretched), top edge on GLYPH_TOP (screen y)
		local c = Wordmark.CROP
		image.AnchorPoint = Vector2.new(0.5, 0)
		image.Position = UDim2.new(0.5, 0, 0, Wordmark.GLYPH_TOP - Wordmark.TOP)
		local sw0 = screenWidth(parent)
		image.Size = UDim2.fromOffset(Wordmark.glyphSize(sw0)) -- explicit pixels: a 0 height parent made the old scale size 0x0
		image.BackgroundTransparency = 1
		image.Image = AssetId.normalize(opts.imageId) or ""
		local ratio = Instance.new("UIAspectRatioConstraint")
		ratio.AspectRatio = c.w / c.h
		ratio.DominantAxis = Enum.DominantAxis.Width
		ratio.Parent = image
		local rx, ry, rw, rh = ImageSpace.rect(c.x, c.y, c.w, c.h, 1536, 1024)
		image.ImageRectOffset = Vector2.new(rx, ry)
		image.ImageRectSize = Vector2.new(rw, rh)
		image.ScaleType = Enum.ScaleType.Stretch
		image.ZIndex = z
		image.Parent = title
		local function resize()
			image.Size = UDim2.fromOffset(Wordmark.glyphSize(screenWidth(image)))
		end
		local gui = image:FindFirstAncestorOfClass("ScreenGui")
		if gui then gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize) end
		task.defer(function()
			if not image.Parent then return end
			resize()
			local ok, studio = pcall(function() return game:GetService("RunService"):IsStudio() end)
			if ok and studio then
				local a, b = image.AbsoluteSize, image.AbsolutePosition
				print(string.format("[WordmarkSize] %dx%d at %d,%d", math.floor(a.X), math.floor(a.Y), math.floor(b.X), math.floor(b.Y)))
				if a.X <= 0 or a.Y <= 0 then warn("[WordmarkSize] the painted wordmark measures 0x0") end
			end
		end)
		return { shadow = shadow, title = title, painted = true }
	end

	title.Text = name
	title.TextColor3 = Color3.new(1, 1, 1) -- the gradient supplies the colour
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, GOLD_TOP),
		ColorSequenceKeypoint.new(1, GOLD_BOTTOM),
	})
	gradient.Parent = title
	local stroke = Instance.new("UIStroke")
	stroke.Color = OUTLINE
	stroke.Thickness = 2
	stroke.Transparency = 0.15
	stroke.Parent = title

	local left, right = flourish(title, "Left", z), flourish(title, "Right", z)
	local function place()
		local half = title.TextBounds.X / 2 + 30
		left.Position = UDim2.new(0.5, -half, 0.5, 0)
		right.Position = UDim2.new(0.5, half, 0.5, 0)
	end
	place()
	title:GetPropertyChangedSignal("TextBounds"):Connect(place)

	return { shadow = shadow, title = title, painted = false }
end

-- The Menu calls this: a failure in the wordmark (painted or plain) must never blank the Menu. Falls back to the plain
-- lettering, then to two empty frames the parallax and reveal code can still move.
-- The equipped Card Set's accent on the wordmark: the painted picture is multiplied by a light tint, the plain lettering gets its gradient
-- Color stops pulled toward the accent (Color only, never Transparency). Both keep 7:1 against the outline (CosmeticSets.wordmarkTint);
-- classic and a set without an accent get the original colours back. Layout is never touched.
function Wordmark.applyTint(title)
	if not title or not title.Parent then return end
	local ok, tint = pcall(function()
		local Kit = require(script.Parent.TavernKit)
		local CS = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("CosmeticSets"))
		return CS.wordmarkTint(Kit.plateSetId())
	end)
	tint = ok and tint or nil
	local function c3(t) return Color3.fromRGB(t[1], t[2], t[3]) end
	local image = title:FindFirstChild("WordmarkImage")
	if image then image.ImageColor3 = tint and c3(tint.image) or Color3.new(1, 1, 1) end
	local gradient = title:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, tint and c3(tint.top) or GOLD_TOP),
			ColorSequenceKeypoint.new(1, tint and c3(tint.bottom) or GOLD_BOTTOM),
		})
	end
end

function Wordmark.safeBuild(parent, opts)
	local ok, result = pcall(Wordmark.build, parent, opts)
	if ok and result then
		pcall(function()
			local Hud = require(script.Parent.HudTheme)
			Wordmark.applyTint(result.title)
			Hud.onSkin(function() Wordmark.applyTint(result.title) end) -- equipping a set re-tints the wordmark at once
			require(script.Parent.CosmeticSetsView).onPreview(function() Wordmark.applyTint(result.title) end)
		end)
		return result
	end
	warn("[Wordmark] painted build failed, using plain lettering: " .. tostring(result))
	local plain = {}
	for k, v in pairs(opts or {}) do plain[k] = v end
	plain.imageId = nil
	local ok2, result2 = pcall(Wordmark.build, parent, plain)
	if ok2 and result2 then return result2 end
	warn("[Wordmark] plain build failed too: " .. tostring(result2))
	local shadow, title = Instance.new("Frame"), Instance.new("Frame")
	for _, f in ipairs({ shadow, title }) do
		f.BackgroundTransparency = 1
		f.Size = UDim2.new(1, 0, 0, 80)
		f.Parent = parent
	end
	return { shadow = shadow, title = title, painted = false }
end

return Wordmark
