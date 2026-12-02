-- The default Classic Tavern set must draw every one of the 52 hand cards as the cheap painted face (one picture), through the REAL
-- Client/SetSkin, Client/ClassicCardFrame, Client/CardFace and Engine ids (CosmeticSets.skinOf, CardFaceArt, CardFacePainted,
-- ConceptTCardFaces), not a stub. Pins the per card object count; a card that falls back to the code drawn face (up to 14 objects)
-- on the default set fails here with its name. Themed sets and Colorblind Suits keep the code drawn face by design.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine
local Perf = require(ENGINE.Gameplay2Perf)

local RANKS = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K" }
local SUITS = { { "♠", false }, { "♥", true }, { "♦", true }, { "♣", false } }
local PAINTED_MAX = 5 -- CardFace frame, PaintedFace picture, ClassicFrame (holder, corner, brass stroke)

local function world(colorblind)
	local FakeGui = require(script.Parent.FakeGui)
	local engine = setmetatable({}, { __index = function(_, name) return { __module = require(ENGINE[name]), __name = name } end })
	function engine.WaitForChild(_, name) return engine[name] end
	local shared = { Engine = engine, WaitForChild = function() return engine end }
	local rs = { Shared = shared, WaitForChild = function() return shared end }
	local stubs = {
		ClientSettings = { get = function(key) return colorblind and key == "colorblindSuits" or false end, onChanged = function() end },
		SetCardFaceLayers = { active = function() return false end, whenReady = function() end },
		ArtAssets = {}, SkinArt = {}, HudKitPreload = { whenReady = function() end }, HudTheme = { setSkin = function() end },
	}
	local env, state = FakeGui.env({ stubs = stubs })
	state.services.ReplicatedStorage = rs
	env.Font = { new = function() return {} end }
	stubs.ClassicCardFrame = FakeGui.load("src/Client/ClassicCardFrame.lua", env)
	local SetSkin = FakeGui.load("src/Client/SetSkin.lua", env)
	stubs.SetSkin = SetSkin
	local CardFace = FakeGui.load("src/Client/CardFace.lua", env)
	return FakeGui, SetSkin, CardFace
end

local function allCards(FakeGui, CardFace, fn)
	for _, rank in ipairs(RANKS) do
		for _, s in ipairs(SUITS) do
			local button = FakeGui.new("TextButton")
			CardFace.build(button, rank, s[1], s[2], 2, false, { rank = rank, suit = s[1] })
			fn(button, rank .. s[1])
		end
	end
end

table.insert(tests, { name = "Painted face budget: on the default set every one of the 52 hand cards builds the painted face, at most 5 objects each", fn = function()
	if not (io and io.open) then return end
	local FakeGui, SetSkin, CardFace = world(false)
	local CS = require(ENGINE.CosmeticSets)
	SetSkin.set(CS.skinOf(CS.getById(CS.DefaultId)))
	expectTrue(SetSkin.ivoryAlone() == true and SetSkin.faceTheme() == nil, "the default set shows the ivory face alone, with no theme")
	local n, worst = 0, 0
	allCards(FakeGui, CardFace, function(button, name)
		n = n + 1
		local face = button:FindFirstChild("CardFace")
		expectTrue(face and face:FindFirstChild("PaintedFace"), name .. " falls back to the code drawn face on the default set (its painted id does not resolve)")
		local c = Perf.count(button, false)
		if c > worst then worst = c end
		expectTrue(c <= PAINTED_MAX, name .. " builds " .. c .. " objects, budget " .. PAINTED_MAX)
	end)
	expectTrue(n == 52, "all 52 cards checked")
	expectTrue(PAINTED_MAX < Perf.FACE_MAX, "the painted face (" .. worst .. " at most) is well under the code drawn cap " .. Perf.FACE_MAX)
end })

table.insert(tests, { name = "Painted face budget: Colorblind Suits keeps the code drawn face, still inside its cap", fn = function()
	if not (io and io.open) then return end
	local FakeGui, SetSkin, CardFace = world(true)
	local CS = require(ENGINE.CosmeticSets)
	SetSkin.set(CS.skinOf(CS.getById(CS.DefaultId)))
	allCards(FakeGui, CardFace, function(button, name)
		expectTrue(not button:FindFirstChild("CardFace"):FindFirstChild("PaintedFace"), name .. " shows no painted face with Colorblind Suits (it needs its suit letter)")
		local c = Perf.count(button, false)
		expectTrue(c <= Perf.FACE_MAX + 4, name .. " builds " .. c .. " objects")
	end)
end })

return tests
