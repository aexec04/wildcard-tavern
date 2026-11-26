--[[
	Client/SetFaceLayers.lua
	The Card Set theme on a card FACE (Engine/SetFaceTheme has the data and the contrast rule). The paper itself is an opaque Frame
	"SetPaper" that CardFace fills from SetFaceTheme.faceFill; this file draws a themed border just inside the card edge
	(optionally doubled) and one small motif in two corners the index leaves free (snowflake, leaf, star ...), each built from at
	most 3 plain Frames. Code only: no art ids, no tweens (Calm mode and Reduce motion are unaffected). The default set has no
	theme and gets nothing from here.

	SetFaceLayers.draw(face, zIndex, rankText, setId) -> true when themed layers were drawn
	SetFaceLayers.motif(parent, shape, cx, cy, size, color, bg, z, name) -> count of Frames made; (cx, cy) are card fractions,
	                                  size is the motif width as a fraction of the parent width (the parent is a 2:3 card)
	SetFaceLayers.theme(setId)        -> the SetFaceTheme table or nil
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SetFaceTheme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("SetFaceTheme"))

local SetFaceLayers = {}

local ASPECT = 2 / 3 -- card width over height

local function c3(t)
	return Color3.fromRGB(t[1], t[2], t[3])
end

function SetFaceLayers.theme(setId)
	return SetFaceTheme.of(setId)
end

local function border(face, name, size, color, thick, z, radius)
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = size
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = z
	f.Parent = face
	if radius then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, radius)
		c.Parent = f
	end
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thick
	s.Transparency = 0.1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f
	return f
end

-- One part of a motif. Coordinates are in motif units (the motif is a 1 x 1 square of `size` card widths): lx, ly offset from the
-- motif centre, pw, ph the part size, rot degrees, round 0..1 corner roundness, ring true for an outline only.
local function part(parent, name, cx, cy, size, z, color, lx, ly, pw, ph, rot, round, ring)
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(cx + lx * size, cy + ly * size * ASPECT)
	f.Size = UDim2.fromScale(pw * size, ph * size * ASPECT)
	f.Rotation = rot or 0
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = z
	f.Parent = parent
	if ring then
		f.BackgroundTransparency = 1
		local s = Instance.new("UIStroke"); s.Color = color; s.Thickness = 1.5; s.Parent = f
	else
		f.BackgroundColor3 = color
	end
	if round and round > 0 then
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(round, 0); c.Parent = f
	end
	return f
end

-- name -> list of parts { lx, ly, pw, ph, rot, round, ring, paper } (paper true: drawn in the background colour)
local MOTIFS = {
	snow = { { 0, 0, 1, 0.14, 0, 1 }, { 0, 0, 1, 0.14, 60, 1 }, { 0, 0, 1, 0.14, 120, 1 } },
	crystal = { { 0, 0, 0.62, 0.62, 45, 0 }, { 0, 0, 1, 0.12, 0, 1 } },
	flame = { { 0, 0.05, 0.55, 0.9, 0, 1 }, { 0, 0.18, 0.24, 0.45, 0, 1, false, true } },
	flag = { { -0.32, 0, 0.1, 1, 0, 0 }, { 0.08, -0.22, 0.62, 0.46, 0, 0 } },
	moon = { { -0.05, 0, 0.9, 0.9, 0, 1 }, { 0.22, -0.12, 0.8, 0.8, 0, 1, false, true } },
	star = { { 0, 0, 1, 0.16, 0, 1 }, { 0, 0, 0.16, 1, 0, 1 }, { 0, 0, 0.5, 0.5, 45, 0 } },
	leaf = { { 0, -0.05, 0.55, 0.95, 40, 1 }, { -0.3, 0.32, 0.5, 0.1, 40, 1 } },
	wave = { { -0.1, -0.22, 1, 0.2, 0, 1 }, { 0.1, 0.2, 1, 0.2, 0, 1 } },
	peak = { { -0.2, 0.18, 0.55, 0.55, 45, 0 }, { 0.15, 0.02, 0.72, 0.72, 45, 0 } },
	sun = { { 0, 0, 0.5, 0.5, 0, 1 }, { 0, 0, 1, 1, 0, 1, true } },
	lantern = { { 0, -0.45, 0.5, 0.1, 0, 0 }, { 0, 0.05, 0.62, 0.78, 0, 0.3 }, { 0, 0.1, 0.28, 0.4, 0, 1, false, true } },
	buoy = { { 0, 0, 1, 1, 0, 1, true }, { 0, 0, 1, 0.16, 0, 0 } },
	goblet = { { 0, -0.2, 0.74, 0.5, 0, 0.5 }, { 0, 0.2, 0.12, 0.4, 0, 0 }, { 0, 0.43, 0.55, 0.12, 0, 0.5 } },
	wheat = { { 0, 0, 0.1, 1, 0, 0 }, { -0.22, -0.18, 0.3, 0.5, -30, 1 }, { 0.22, -0.18, 0.3, 0.5, 30, 1 } },
}
SetFaceLayers.MOTIFS = MOTIFS

function SetFaceLayers.motif(parent, shape, cx, cy, size, color, bg, z, name)
	local def = MOTIFS[shape] or MOTIFS.star
	for i, d in ipairs(def) do
		-- a part marked 8th element `true` takes the background colour (a cut-out); the 7th is ring
		local col = d[8] and bg or color
		part(parent, name .. i, cx, cy, size, z, col, d[1], d[2], d[3], d[4], d[5], d[6], d[7])
	end
	return #def
end

function SetFaceLayers.draw(face, zIndex, rankText, setId)
	local theme = SetFaceTheme.of(setId)
	if not theme or not face then return false end
	local z = zIndex + 2
	local edge, accent = c3(theme.edge), c3(theme.accent)
	local paper = c3(SetFaceTheme.drawnPaper(theme)) -- the live face paper (an opaque fill in exactly this colour)
	border(face, "SetFaceEdge", UDim2.fromScale(0.94, 0.955), edge, theme.thick, z, 5)
	if theme.double then
		border(face, "SetFaceEdge2", UDim2.fromScale(0.88, 0.91), accent, 1, z, nil)
	end
	local size = 0.085 * SetFaceTheme.ornamentScale(rankText)
	SetFaceLayers.motif(face, theme.shape, 0.86, 0.085, size, accent, paper, z, "SetFaceOrnTR")
	SetFaceLayers.motif(face, theme.shape, 0.14, 0.915, size, accent, paper, z, "SetFaceOrnBL")
	return true
end

return SetFaceLayers
