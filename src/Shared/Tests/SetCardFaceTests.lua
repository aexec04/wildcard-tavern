-- Illustrated Card Set card faces (Engine/SetCardFaces, Client/SetCardFaceLayers, art category card_faces, pilot Meadow Picnic).
-- Card sizes come from the live hand functions (Gameplay2Layout, ConceptTLayout, HandSizing) at 1920x1080, 1404x1080, 1280x720, 844x390 and 390x844.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine
local SIZES = { { 1920, 1080 }, { 1404, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 } }
local RANKS = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K" }
local SUITS = { "\u{2660}", "\u{2665}", "\u{2666}", "\u{2663}" }

local function readFile(path)
	local f = io and io.open and io.open(path, "r")
	if not f then return nil end
	local s = f:read("a")
	f:close()
	return s
end

local function handCardWidth(W, H)
	local HS = require(ENGINE.HandSizing)
	local L = require(ENGINE.Gameplay2Layout)
	local CT = require(ENGINE.ConceptTLayout)
	local r = L.rects(W, H)
	local hf = CT.handFor(r.hand, W, 8)
	return (HS.cardSize(W, hf.w, hf.h, 8))
end

local function fakeMap(set, pieces)
	local SCF = require(ENGINE.SetCardFaces)
	local m, n = {}, 100000
	for _, p in ipairs(pieces or SCF.PIECES) do n = n + 1; m[SCF.key(set, p)] = "rbxassetid://" .. n end
	return m
end

table.insert(tests, { name = "Card faces: a set with no frame id has no art (today's tinted look stays), a recorded set lists its pieces, 0 and empty ids are ignored", fn = function()
	local SCF = require(ENGINE.SetCardFaces)
	expectTrue(SCF.images("meadow_picnic", {}) == nil and not SCF.hasArt("meadow_picnic", {}), "empty map: no art")
	expectTrue(not SCF.hasArt("meadow_picnic", { meadow_picnic__ace_spades = "rbxassetid://5555555" }), "pieces without the frame: still no art")
	expectTrue(not SCF.hasArt("meadow_picnic", { meadow_picnic__frame = "rbxassetid://0" }) and not SCF.hasArt("meadow_picnic", { meadow_picnic__frame = "" }), "id 0 and empty are not art")
	expectTrue(not SCF.hasArt(nil, fakeMap("meadow_picnic")), "no set id: no art")
	local m = fakeMap("meadow_picnic")
	expectTrue(SCF.hasArt("meadow_picnic", m) and not SCF.hasArt("winter_evening", m), "art belongs to its set only")
	expectTrue(#SCF.urls("meadow_picnic", m) == 12 and #SCF.PIECES == 12, "twelve pieces per set")
	expectTrue(SCF.images("meadow_picnic", { meadow_picnic__frame = "rbxassetid://1234567" }).frame ~= nil, "a frame alone is enough to draw (pieces fall back)")
	expectTrue(type(require(ENGINE.SetCardFaceArt)) == "table", "the generated map loads")
	local CA = require(ENGINE.ContentArt)
	expectTrue(type(CA.set_card_faces) == "table", "ContentArt registers set_card_faces")
end })

table.insert(tests, { name = "Card faces: Ace and court use their picture, number cards one painted pip per symbol, Colorblind Suits and missing pieces fall back to live text", fn = function()
	local SCF = require(ENGINE.SetCardFaces)
	local imgs = SCF.images("meadow_picnic", fakeMap("meadow_picnic"))
	for i, s in ipairs(SUITS) do
		local a = SCF.layout("A", s, imgs, false)
		expectTrue(#a.items == 1 and a.items[1].piece == "ace_" .. ({ "spades", "hearts", "diamonds", "clubs" })[i] and #a.glyphs == 0, "Ace of suit " .. i .. " is its own ornament")
	end
	for r, piece in pairs({ J = "court_j", Q = "court_q", K = "court_k" }) do
		local c = SCF.layout(r, SUITS[2], imgs, false)
		expectTrue(#c.items == 1 and c.items[1].piece == piece, r .. " is the set's own court picture")
	end
	for n = 2, 10 do
		local l = SCF.layout(tostring(n), SUITS[3], imgs, false)
		expectTrue(#l.items == n and #l.glyphs == 0, n .. " has " .. n .. " painted pips")
		local cb = SCF.layout(tostring(n), SUITS[3], imgs, true)
		expectTrue(#cb.items == 0 and #cb.glyphs == n, n .. " with Colorblind Suits keeps text pips in the per suit ink")
	end
	local partial = SCF.images("meadow_picnic", { meadow_picnic__frame = "rbxassetid://1234567" })
	expectTrue(#SCF.layout("A", SUITS[1], partial, false).glyphs == 1 and #SCF.layout("K", SUITS[1], partial, false).glyphs == 1 and #SCF.layout("7", SUITS[1], partial, false).glyphs == 7, "no piece pictures: the big suit symbol and text pips")
end })

table.insert(tests, { name = "Card faces: at 1920x1080, 1404x1080, 1280x720, 844x390 and 390x844 the index sits inside the card and its ink reads, pips measure 11 px or more, stay inside and keep apart", fn = function()
	local SCF = require(ENGINE.SetCardFaces)
	local SFT = require(ENGINE.SetFaceTheme)
	local imgs = SCF.images("meadow_picnic", fakeMap("meadow_picnic"))
	local smallest = 1e9
	for _, sz in ipairs(SIZES) do
		local W, H = sz[1], sz[2]
		local cw = handCardWidth(W, H)
		local ch = cw * SCF.ASPECT
		smallest = math.min(smallest, cw)
		local key = W .. "x" .. H .. " card " .. cw
		for _, rank in ipairs(RANKS) do
			local L = SCF.layout(rank, SUITS[1], imgs, true) -- colorblind adds the letter box too
			-- index boxes inside the card; the text (never under 20 px, two characters at most) stays inside as well
			for name, b in pairs(L.index) do
				local right = (name == "bottom" or name == "letter") and b.x or b.x + b.w -- bottom and letter are anchored at their right edge
				expectTrue(b.x >= 0 and right <= 1.0001 and b.y >= 0 and b.y <= 1, key .. " index box " .. name .. " inside the card")
			end
			local textW = (rank == "10" and 2 or 1) * 20 * 0.62
			expectTrue(L.index.rank.x * cw + textW <= cw and L.index.suit.x * cw + 20 * 0.7 <= cw, key .. " rank " .. rank .. " text stays inside the card")
			expectTrue(L.index.bottom.x * cw - 20 * 0.7 >= 0 and L.index.bottom.y <= 1 and L.index.letter.x <= 1 and L.index.letter.y >= 0, key .. " the bottom suit and colorblind letter stay inside")
			expectTrue(L.index.rank.y + L.index.rank.h <= L.index.suit.y + 0.0001 + 0.005, key .. " rank and suit rows do not overlap")
			local paintedL = SCF.layout(rank, SUITS[2], imgs, false)
			local boxes = {}
			for _, it in ipairs(paintedL.items) do
				local w, h = it.w * cw, it.h * ch
				local x, y = it.x * cw, it.y * ch
				expectTrue(x - w / 2 >= 0 and x + w / 2 <= cw and y - h / 2 >= 0 and y + h / 2 <= ch, key .. " " .. rank .. " " .. it.name .. " inside the card")
				if tonumber(rank) then
					expectTrue(w >= SCF.MIN_PIP_PX - 0.1 or cw < 48, key .. " pip measures " .. w .. " px")
					expectTrue(it.w * 48 >= SCF.MIN_PIP_PX - 0.1, "a pip measures " .. SCF.MIN_PIP_PX .. " px even on a 48 px card")
					boxes[#boxes + 1] = { x - w / 2, y - h / 2, x + w / 2, y + h / 2, w * w }
				end
			end
			for i = 1, #boxes do
				for j = i + 1, #boxes do
					local a, b = boxes[i], boxes[j]
					local ox = math.max(0, math.min(a[3], b[3]) - math.max(a[1], b[1]))
					local oy = math.max(0, math.min(a[4], b[4]) - math.max(a[2], b[2]))
					expectTrue(ox * oy <= SCF.MAX_PIP_OVERLAP * a[5] + 0.01, key .. " " .. rank .. " pips " .. i .. " and " .. j .. " keep apart")
				end
			end
		end
	end
	expectTrue(smallest <= 60, "the smallest live hand card is a phone card (" .. smallest .. " wide)")
	-- ink reads on the darkest paper: the Meadow dark and red ink, 4.5:1
	local t = SFT.of("meadow_picnic")
	expectTrue(SFT.ratio(t.ink.black, SCF.PAPER) >= 4.5 and SFT.ratio(t.ink.red, SCF.PAPER) >= 4.5, "index ink reads 4.5:1 on the darkest paper")
	expectTrue(SFT.ratio(t.ink.black, SCF.PAPER) >= 7, "dark ink is 7:1 on the paper")
end })

-- the client layer on a fake Roblox, built from the same SetCardFaces layout the live card uses
local function clientEnv()
	if not (io and io.open) then return nil end
	local FakeGui = require(script.Parent.FakeGui)
	local SCF = require(ENGINE.SetCardFaces)
	local env, state = FakeGui.env({})
	local folder = FakeGui.folder({ SetCardFaces = SCF })
	state.services.ReplicatedStorage = { WaitForChild = function() return { WaitForChild = function() return folder end } end }
	local Layers = FakeGui.load("src/Client/SetCardFaceLayers.lua", env)
	local function mk(parent, name, text, color, size, pos, anchor, xAlign, z)
		local l = FakeGui.new("TextLabel")
		l.Name, l.Text, l.TextColor3, l.Size, l.Position, l.ZIndex, l.TextXAlignment = name, text, color, size, pos, z, xAlign
		l.Parent = parent
		local c = FakeGui.new("UITextSizeConstraint")
		c.MinTextSize = 20
		c.Parent = l
		return l
	end
	return FakeGui, SCF, Layers, mk, state
end

table.insert(tests, { name = "Card faces: no art, or art not loaded yet, draws nothing here (the tinted look stays); with art the picture frame, painted centre and live index are built and counted", fn = function()
	if not (io and io.open) then return end
	local FakeGui, SCF, Layers, mk, state = clientEnv()
	local real = SCF.art
	expectTrue(not Layers.active("meadow_picnic"), "the shipped map has no ids yet: inactive")
	SCF.art = fakeMap("meadow_picnic")
	local ok, err = pcall(function()
		expectTrue(not Layers.active("meadow_picnic"), "art recorded but not loaded: inactive, the tinted look draws meanwhile")
		local done = 0
		Layers.whenReady("winter_evening", function() done = done + 1 end)
		expectTrue(done == 0 and not Layers.active("winter_evening"), "a set with no art never loads and never redraws")
		Layers.whenReady("meadow_picnic", function() done = done + 1 end)
		expectTrue(done == 1 and Layers.active("meadow_picnic"), "loaded: active, and the redraw callback ran once")
		local total, hand = 0, 0
		for _, rank in ipairs(RANKS) do
			for _, suit in ipairs(SUITS) do
				for _, cb in ipairs({ false, true }) do
					local face = FakeGui.new("Frame")
					local n = Layers.build(face, { setId = "meadow_picnic", rankText = rank, suitText = suit, zIndex = 5, ink = {}, indexInk = {}, colorblind = cb, suitLetter = cb and "S" or nil, mk = mk })
					local want = SCF.instanceCount(rank, cb, SCF.images("meadow_picnic"), suit)
					expectTrue(n == want, rank .. " colorblind=" .. tostring(cb) .. " built " .. n .. " instances, counted " .. want)
					expectTrue(n <= SCF.MAX_PER_CARD, rank .. " stays within " .. SCF.MAX_PER_CARD .. " instances")
					local frame = face:FindFirstChild("SetFaceFrame")
					expectTrue(frame and frame.Image == "rbxassetid://100001" and frame.ZIndex == 6, "the frame picture is the paper, above the table")
					expectTrue(face:FindFirstChild("SetPaper") == nil and face:FindFirstChild("SetFaceEdge") == nil, "no tint skin under the picture")
					for _, name in ipairs({ "CornerRank", "CornerSuit", "BottomSuit" }) do
						local lab = face:FindFirstChild(name)
						expectTrue(lab and lab.ZIndex > 6 and lab.TextStrokeTransparency < 1, name .. " is live text above the picture with a paper outline")
					end
					expectTrue(face:FindFirstChild("CornerRank").Text == rank, "the rank is live text")
					total = total + n
				end
			end
		end
		-- a hand of 8 plus the 5 card play copy, the worst ranks (a painted 10 is 18 Instances)
		for i = 1, 13 do
			local face = FakeGui.new("Frame")
			hand = hand + Layers.build(face, { setId = "meadow_picnic", rankText = "10", suitText = SUITS[2], zIndex = 5, ink = {}, indexInk = {}, colorblind = false, mk = mk })
		end
		expectTrue(hand <= 13 * SCF.MAX_PER_CARD, "13 cards add " .. hand .. " Instances, within " .. 13 * SCF.MAX_PER_CARD)
		expectTrue(SCF.instanceCount("10", false, SCF.images("meadow_picnic"), SUITS[2]) < 2 + 2 * 10 + 6 + 10, "painted pips are one Instance each, cheaper than the text pips")
	end)
	SCF.art = real
	if not ok then error(err, 0) end
end })

table.insert(tests, { name = "Card faces: wiring, art never preloads, Calm mode has no tween, text floor 15 px", fn = function()
	local CA = require(ENGINE.ContentArt)
	for _, phase in ipairs(CA.PreloadPlan) do
		for _, item in ipairs(phase.items) do expectTrue(item[1] ~= "set_card_faces", "set_card_faces is not in the " .. phase.name .. " preload phase") end
	end
	local lazy = false
	for _, c in ipairs(CA.LazyCategories) do if c == "set_card_faces" then lazy = true end end
	expectTrue(lazy, "set_card_faces is a lazy category")
	local layers, face, skin = readFile("src/Client/SetCardFaceLayers.lua"), readFile("src/Client/CardFace.lua"), readFile("src/Client/SetSkin.lua")
	if not layers then return end
	expectTrue(not layers:find("TweenService", 1, true) and not layers:find("TweenInfo", 1, true), "the face art has no tween (Calm mode)")
	expectTrue(not layers:find("ContentArt.preload", 1, true) and not layers:find("preloadAll", 1, true), "the layer never joins the launch preload")
	expectTrue(layers:find("PreloadAsync", 1, true) and layers:find("whenReady", 1, true), "the set's pictures load when the set is equipped")
	expectTrue(not layers:find("TextSize%s*=") , "the layer sets no text size of its own: CardFace.makeLabel keeps the floor")
	expectTrue(face:find("MinTextSize = 20", 1, true) ~= nil, "CardFace labels keep their 20 px floor (above the 15 px rule)")
	expectTrue(face:find("SetCardFaceLayers", 1, true) and face:find("SCFL.active(setId)", 1, true), "CardFace asks the layer first and keeps its own look when inactive")
	expectTrue(face:find("function CardFace.refresh", 1, true) ~= nil, "loaded art redraws the live cards")
	expectTrue(skin:find("SetCardFaceLayers", 1, true) and skin:find("whenReady", 1, true), "SetSkin.set starts the lazy load")
end })

table.insert(tests, { name = "Card faces: 168 prompts (14 sets x 12), Meadow Picnic is the pilot and every other set is held, house words kept", fn = function()
	local raw = readFile("tools/patron_art/prompts.json")
	if not raw then return end
	local gen = readFile("tools/patron_art/generate_patron_art.py")
	expectTrue(gen:find('"card_faces"', 1, true) and gen:find("--set", 1, true) and gen:find("include-held", 1, true), "the generator registers card_faces, --set and --include-held")
	local SCF = require(ENGINE.SetCardFaces)
	local n, meadow = 0, 0
	for id in raw:gmatch('"([%w_]+__[%w_]+)": "') do
		for _, p in ipairs(SCF.PIECES) do
			if id:sub(-#p - 2) == "__" .. p then n = n + 1; if id:sub(1, 14) == "meadow_picnic_" then meadow = meadow + 1 end end
		end
	end
	expectTrue(meadow >= 12, "twelve Meadow Picnic prompts (found " .. meadow .. ")")
	expectTrue(raw:find('"card_face_held_sets"', 1, true) and not raw:find('"meadow_picnic",\n    "riverside', 1, true), "a held list exists")
	local from = raw:find('"card_face_subjects"', 1, true)
	local to = raw:find('"card_face_held_sets"', 1, true)
	expectTrue(from and to, "the card face prompts are in prompts.json")
	local block = raw:sub(from, to)
	expectTrue(not block:find("Balatro", 1, true) and not block:find("\u{2014}", 1, true), "no trademark word and no em dash in the prompts")
	local pieces = 0
	for _ in block:gmatch('"[%w_]+__[%w_]+": "') do pieces = pieces + 1 end
	expectTrue(pieces == 168, "168 prompts, found " .. pieces)
	expectTrue(not raw:find('"card_face_held_sets": [^%]]*"meadow_picnic"'), "Meadow Picnic is not held")
end })

return tests
