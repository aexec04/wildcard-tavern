--[[
	Client/SetCardFaceLayers.lua
	The illustrated Card Set card face (Engine/SetCardFaces has the pieces and every position; art category card_faces).
	When the equipped set has a recorded frame picture AND its pictures have finished loading, a card face is built here instead of the
	tinted code face: the set's own painted face as the paper and border, a painted ornament for each Ace, a painted Jack, Queen or King,
	and painted pips on number cards. The corner rank and suit stay live text in dark ink with a soft paper outline, so cards stay
	readable, Colorblind Suits keeps its marks and letter, and the 15 px text floor of CardFace.makeLabel still holds.
	No art recorded, or not loaded yet: active() is false and CardFace draws today's tinted look unchanged.
	Pictures load lazily, once, when the set becomes the equipped one (whenReady); never in ContentArt.PreloadPlan. No tweens (Calm mode).

	SetCardFaceLayers.active(setId)          -> true when the set has face art and it is loaded
	SetCardFaceLayers.whenReady(setId, fn)   -> loads the set's pictures if it has any, then marks it ready and calls fn
	SetCardFaceLayers.build(face, spec)      -> draws the layers into the CardFace frame and returns the Instances added
	  spec = { setId, rankText, suitText, zIndex, ink, indexInk, colorblind, suitLetter, mk = CardFace's label maker }
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SCF = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("SetCardFaces"))

local SetCardFaceLayers = {}

local ready = {} -- setId -> true once the pictures were requested and finished

local function c3(t)
	return Color3.fromRGB(t[1], t[2], t[3])
end

function SetCardFaceLayers.active(setId)
	return setId ~= nil and ready[setId] == true and SCF.hasArt(setId)
end

function SetCardFaceLayers.whenReady(setId, fn)
	if not setId or not SCF.hasArt(setId) then return end -- no art: nothing to load, nothing to redraw
	if ready[setId] then
		if fn then fn() end
		return
	end
	local list = SCF.urls(setId)
	task.spawn(function()
		pcall(function() game:GetService("ContentProvider"):PreloadAsync(list) end) -- a failed load never blocks the set
		ready[setId] = true
		if fn then fn() end
	end)
end

local function picture(face, name, image, z, x, y, w, h, scale)
	local p = Instance.new("ImageLabel")
	p.Name = name
	p.BackgroundTransparency = 1
	p.Image = image
	p.ScaleType = scale
	p.AnchorPoint = Vector2.new(0.5, 0.5)
	p.Position = UDim2.fromScale(x, y)
	p.Size = UDim2.fromScale(w, h)
	p.ZIndex = z
	p.Active = false
	p.Parent = face
	return p
end

function SetCardFaceLayers.build(face, spec)
	local images = SCF.images(spec.setId)
	if not images then return 0 end
	local z = spec.zIndex
	local before = #face:GetDescendants()
	-- the set's own face is the paper and border; it fills the card and takes the card's rounded corner
	local frame = Instance.new("ImageLabel")
	frame.Name = "SetFaceFrame"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = c3(SCF.PAPER) -- shows paper, never the table, for the instant before a picture draws
	frame.BackgroundTransparency = 0
	frame.BorderSizePixel = 0
	frame.Image = images.frame
	frame.ScaleType = Enum.ScaleType.Stretch
	frame.ZIndex = z + 1
	frame.Active = false
	frame.Parent = face
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, SCF.FRAME_CORNER)
	corner.Parent = frame

	local L = SCF.layout(spec.rankText, spec.suitText, images, spec.colorblind)
	for _, it in ipairs(L.items) do
		picture(face, it.name, images[it.piece], z + 2, it.x, it.y, it.w, it.h, Enum.ScaleType.Fit)
	end
	for _, g in ipairs(L.glyphs) do
		spec.mk(face, g.name, spec.suitText, spec.ink, UDim2.fromScale(g.w, g.h), UDim2.fromScale(g.x, g.y), Vector2.new(0.5, 0.5), nil, z + 2)
	end
	local I = L.index
	local stroke = c3(SCF.STROKE)
	local rank = spec.mk(face, "CornerRank", spec.rankText, spec.indexInk, UDim2.fromScale(I.rank.w, I.rank.h), UDim2.fromScale(I.rank.x, I.rank.y), nil, Enum.TextXAlignment.Left, z + 3)
	local suit = spec.mk(face, "CornerSuit", spec.suitText, spec.indexInk, UDim2.fromScale(I.suit.w, I.suit.h), UDim2.fromScale(I.suit.x, I.suit.y), nil, Enum.TextXAlignment.Left, z + 3)
	local bottom = spec.mk(face, "BottomSuit", spec.suitText, spec.indexInk, UDim2.fromScale(I.bottom.w, I.bottom.h), UDim2.fromScale(I.bottom.x, I.bottom.y), Vector2.new(1, 1), Enum.TextXAlignment.Right, z + 3)
	for _, lab in ipairs({ rank, suit, bottom }) do -- a soft paper outline keeps the ink readable over any flourish
		lab.TextStrokeColor3 = stroke
		lab.TextStrokeTransparency = 0.5
	end
	if spec.colorblind and spec.suitLetter then
		local l = spec.mk(face, "SuitLetter", spec.suitLetter, spec.indexInk, UDim2.fromScale(I.letter.w, I.letter.h), UDim2.fromScale(I.letter.x, I.letter.y), Vector2.new(1, 0), Enum.TextXAlignment.Right, z + 3)
		l.TextStrokeColor3 = stroke
		l.TextStrokeTransparency = 0.5
	end
	return #face:GetDescendants() - before
end

return SetCardFaceLayers
