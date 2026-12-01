-- Client performance budgets: object counts measured from the same builders the live table uses (CardFace.build, the contact shadow,
-- SoftGlow, RoomLights data) on the fake Roblox, plus source guards for the hand card's fixed parts. A change that adds objects to a
-- hand card or a light fails here with the number, so the 1,500 GuiObject budget cannot creep back (Engine/Gameplay2Perf).
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine
local Perf = require(ENGINE.Gameplay2Perf)

local RANKS = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K" }
local SUITS = { { "♠", false }, { "♥", true }, { "♦", true }, { "♣", false } }

-- The fake client: CardFace and the contact shadow load from source, the engine modules are the real ones.
local function cardEnv(opts)
	if not (io and io.open) then return nil end
	local FakeGui = require(script.Parent.FakeGui)
	local engineMaps = { ConceptTCardFaces = opts.painted and require(ENGINE.ConceptTCardFaces) or {}, ConceptTCardArt = opts.painted and require(ENGINE.ConceptTCardArt) or {} }
	local engine = setmetatable({}, { __index = function(_, name)
		local mod = engineMaps[name] or require(ENGINE[name])
		return { __module = mod, __name = name }
	end })
	function engine.WaitForChild(_, name) return engine[name] end
	local shared = { Engine = engine, WaitForChild = function() return engine end }
	local rs = { Shared = shared, WaitForChild = function() return shared end }
	local stubs = {
		ClientSettings = { get = function() return false end, onChanged = function() end },
		SetSkin = { get = function() return { id = "classic" } end, ivoryAlone = function() return true end, faceTheme = function() return nil end,
			indexInfo = function() return nil end, cardLayers = function() end },
		SetCardFaceLayers = { active = function() return false end },
		ArtAssets = {}, SkinArt = {},
	}
	local env, state = FakeGui.env({ stubs = stubs })
	state.services.ReplicatedStorage = rs
	env.Font = { new = function() return {} end }
	return FakeGui, env, stubs
end

-- every rank and suit of a hand card: the objects CardFace.build adds below the button
local function faceCounts(opts)
	local FakeGui, env = cardEnv(opts)
	if not FakeGui then return nil end
	local CardFace = FakeGui.load("src/Client/CardFace.lua", env)
	local worst, worstKey, total, n = 0, nil, 0, 0
	for _, rank in ipairs(RANKS) do
		for _, s in ipairs(SUITS) do
			local button = FakeGui.new("TextButton")
			CardFace.build(button, rank, s[1], s[2], 2, false, { rank = rank, suit = s[1] })
			local c = Perf.count(button, false)
			total, n = total + c, n + 1
			if c > worst then worst, worstKey = c, rank .. s[1] end
		end
	end
	return worst, total / n, worstKey
end

table.insert(tests, { name = "Perf budget: a plain hand card face stays at or under its object cap (code drawn worst case and painted)", fn = function()
	if not (io and io.open) then return end
	local worst, mean, key = faceCounts({ painted = false })
	expectTrue(worst <= Perf.FACE_MAX, "a code drawn card face builds " .. worst .. " objects (" .. key .. "), cap " .. Perf.FACE_MAX)
	expectTrue(mean <= Perf.FACE_MEAN_MAX, "the mean code drawn face is " .. mean .. " objects, cap " .. Perf.FACE_MEAN_MAX)
	local pWorst = faceCounts({ painted = true })
	expectTrue(pWorst <= worst, "a painted face (" .. pWorst .. ") is never heavier than the code drawn one (" .. worst .. ")")
end })

table.insert(tests, { name = "Perf budget: the contact shadow under a hand card is one holder and three discs", fn = function()
	if not (io and io.open) then return end
	local FakeGui, env = cardEnv({})
	local Lip = FakeGui.load("src/Client/PlayRailLip.lua", env)
	local slot = FakeGui.new("Frame")
	Lip.addCardShadow(slot)
	expectTrue(Perf.count(slot, false) == Perf.SHADOW_OBJECTS, "the shadow builds " .. Perf.count(slot, false) .. " objects, budget " .. Perf.SHADOW_OBJECTS)
	Lip.addCardShadow(slot)
	expectTrue(Perf.count(slot, false) == Perf.SHADOW_OBJECTS, "adding the shadow twice builds it once")
end })

table.insert(tests, { name = "Perf budget: a whole hand of 8 worst case cards fits the hand budget, built from the real face, shadow and the fixed card parts", fn = function()
	if not (io and io.open) then return end
	local worst = faceCounts({ painted = false })
	local perCard = Perf.CARD_FIXED + Perf.SHADOW_OBJECTS + worst
	expectTrue(perCard <= Perf.CARD_MAX, "one hand card is " .. perCard .. " objects, cap " .. Perf.CARD_MAX)
	expectTrue(perCard * Perf.HAND_CARDS <= Perf.HAND_MAX, "a hand of " .. Perf.HAND_CARDS .. " is " .. perCard * Perf.HAND_CARDS .. " objects, cap " .. Perf.HAND_MAX)
	-- the fixed parts are the GuiObjects rebuildHand makes per card itself: count them in the source so the constant cannot drift
	local f = assert(io.open("src/Client/init.client.lua", "r")); local src = f:read("a"); f:close()
	local a = src:find("local function rebuildHand", 1, true)
	local b = src:find("refreshHandSort = function", a, true)
	expectTrue(a and b, "rebuildHand is where the test expects it")
	local body, fixed = src:sub(a, b), 0
	for class in body:gmatch('Instance%.new%("(%a+)"%)') do
		if Perf.GUI_CLASSES[class] then fixed = fixed + 1 end
	end
	-- slot, button, CardArt are always built; the badge is optional (one more); no PickEdge: it is built on the first pick
	expectTrue(fixed <= Perf.CARD_FIXED + 1, "rebuildHand creates " .. fixed .. " GuiObjects per card, budget " .. Perf.CARD_FIXED .. " plus the optional badge")
	expectTrue(not body:find('"PickEdge"', 1, true), "the pick edge is not built per card in rebuildHand (built on the first pick)")
	expectTrue(src:find('e.Name = "PickEdge"', 1, true) ~= nil and src:find("if not edge and isSelected then", 1, true) ~= nil, "the pick edge is built once, when a card is first picked")
end })

table.insert(tests, { name = "Perf budget: one glow is at most 33 objects and a room's lights at most 4 glows plus its motes", fn = function()
	if not (io and io.open) then return end
	local FakeGui, env = cardEnv({})
	env.script = { Parent = setmetatable({}, { __index = function(_, name) return { __module = ({ ClientSettings = { getRaw = function() return false end, onChanged = function() end } })[name], __name = name } end }) }
	local Glow = FakeGui.load("src/Client/SoftGlow.lua", env)
	local parent = FakeGui.new("Frame")
	Glow.build(parent, { name = "G", color = { R = 1, G = 1, B = 1 }, position = env.UDim2.new(0, 0, 0, 0), size = env.UDim2.new(0, 10, 0, 10), peak = 0.2 })
	expectTrue(Perf.count(parent, false) <= Perf.GLOW_MAX, "one SoftGlow builds " .. Perf.count(parent, false) .. " objects, cap " .. Perf.GLOW_MAX)
	local Lights = require(ENGINE.RoomLights)
	for name, def in pairs(Lights.ROOMS) do
		local objects = #def.spots * Perf.GLOW_MAX + Lights.moteCount(name)
		expectTrue(#def.spots <= Perf.ROOM_SPOTS_MAX, name .. " has " .. #def.spots .. " light spots, cap " .. Perf.ROOM_SPOTS_MAX)
		expectTrue(objects <= Perf.ROOM_LIGHT_MAX, name .. " lights are up to " .. objects .. " objects, cap " .. Perf.ROOM_LIGHT_MAX)
	end
end })

table.insert(tests, { name = "Perf budget: the play table budget sits under the global limit and the live audit count is judged by it", fn = function()
	expectTrue(Perf.TABLE_MAX < Perf.LIMIT, "the table budget is under the 1,500 limit")
	expectTrue(Perf.tableVerdict(546) == "ok" and Perf.tableVerdict(Perf.TABLE_MAX) == "over", "546 live objects (measured) is ok, the budget itself is over")
	expectTrue(Perf.HAND_MAX < Perf.TABLE_MAX, "the hand is a part of the table budget")
end })

table.insert(tests, { name = "Perf lint: no per frame connection outside the reviewed list and FxLoop (tools/lint_frame_loops.lua)", fn = function()
	if not (io and io.popen) then return end
	local ok, fails = pcall(dofile, "tools/lint_frame_loops.lua")
	expectTrue(ok, "the lint runs: " .. tostring(fails))
	expectTrue(fails == 0, tostring(fails) .. " file(s) with a new RenderStepped or Heartbeat loop; use Client/FxLoop.add or review tools/lint_frame_loops.lua")
end })

return tests
