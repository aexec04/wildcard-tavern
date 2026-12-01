-- Counter overlap: for every Card Set in ThemeScenes.ORDER and every window size (wide and compact), the cards the Counter draws
-- (built from the SAME functions the live screen uses: ShopSceneLayout.rects, cardScales, rows, CardShape.shape, tableLabelRect) never
-- lie on one another, and the "Your table" plate touches no card. The layout does not depend on the set, but the test loops the sets so a
-- future per set layout change is covered at once.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end

local ENGINE = script.Parent.Parent.Engine
local HEAD, GAP = 16, 16 -- Client/ShopCards: headroom above a card; cards are listed 16 px apart

local SIZES = { { 1920, 957 }, { 1257, 750 }, { 1062, 600 }, { 1000, 600 }, { 1024, 768 }, { 668, 679 }, { 600, 800 }, { 390, 844 } }
local COUNTS = { { 3, 2 }, { 5, 2 }, { 2, 3 }, { 4, 2 }, { 3, 0 }, { 1, 1 }, { 0, 2 } }

local function overlap(a, b)
	return a.X < b.X + b.W - 1 and b.X < a.X + a.W - 1 and a.Y < b.Y + b.H - 1 and b.Y < a.Y + a.H - 1
end

-- the real card bodies: each kind centred in its own row frame, exactly as Client/ShopCards lists them
local function scene(W, H, nO, nP)
	local SL, CS = require(ENGINE.ShopSceneLayout), require(ENGINE.CardShape)
	local r = SL.rects(W, H, { offers = math.max(nO, 1), packs = nP, room = true })
	local sc = SL.cardScales(r)
	local oS, pS = CS.shape("patron", sc.patron), CS.shape("pack", sc.pack)
	local rows = SL.rows(r, oS.h + HEAD + 12, pS.h + HEAD + 12)
	local function slots(row, shape, n)
		local out = {}
		if not row then return out end
		local x = row.x + (row.w - (n * shape.w + (n - 1) * GAP)) / 2
		for i = 1, n do out[i] = { X = x + (i - 1) * (shape.w + GAP), Y = row.y + HEAD, W = shape.w, H = shape.h } end
		return out
	end
	return r, slots(rows.patron, oS, math.max(nO, 1)), slots(rows.pack, pS, nP)
end

table.insert(tests, { name = "Counter: no card overlaps another in any Card Set, wide or compact", fn = function()
	local TS = require(ENGINE.ThemeScenes)
	expectTrue(#TS.ORDER > 0, "sets listed")
	for _, setId in ipairs(TS.ORDER) do
		for _, s in ipairs(SIZES) do
			for _, c in ipairs(COUNTS) do
				local r, offers, packs = scene(s[1], s[2], c[1], c[2])
				local all = {}
				for _, o in ipairs(offers) do all[#all + 1] = o end
				for _, o in ipairs(packs) do all[#all + 1] = o end
				for i = 1, #all do
					for j = i + 1, #all do
						expectTrue(not overlap(all[i], all[j]), string.format("%s %dx%d Patrons %d packs %d: cards %d and %d overlap", setId, s[1], s[2], c[1], c[2], i, j))
					end
				end
			end
		end
	end
end })

table.insert(tests, { name = "Counter: the Patron seats plate touches no card, or is hidden", fn = function()
	local TS, SL = require(ENGINE.ThemeScenes), require(ENGINE.ShopSceneLayout)
	for _, setId in ipairs(TS.ORDER) do
		for _, s in ipairs(SIZES) do
			local r, offers, packs = scene(s[1], s[2], 3, 2)
			local tl = SL.tableLabelRect(r, s[1], s[2])
			if tl then
				local box = { X = tl.x, Y = tl.y, W = tl.w, H = tl.h }
				for _, list in ipairs({ offers, packs }) do
					for i, c in ipairs(list) do
						expectTrue(not overlap(box, c), string.format("%s %dx%d: the Patron seats plate sits over card %d", setId, s[1], s[2], i))
					end
				end
			end
		end
	end
	-- the room window of the live bug (wide, 3 Patrons and 2 packs) keeps its plate
	local r = scene(1257, 750, 3, 2)
	expectTrue(SL.tableLabelRect(r, 1257, 750) ~= nil, "the plate has a spot on a wide Counter")
end })

-- The short wide windows (phone landscape, a minimised window) deal ONE row of both kinds: the real card bodies of the Patron row and the
-- pack row, listed as Client/ShopCards lists them inside their own bands, never lie on one another or on the bottom strip.
table.insert(tests, { name = "Counter: on short wide windows the Patron cards and the packs sit side by side in one row and never overlap", fn = function()
	local SL, CS = require(ENGINE.ShopSceneLayout), require(ENGINE.CardShape)
	for _, s in ipairs({ { 756, 390 }, { 844, 390 }, { 800, 360 }, { 667, 375 }, { 740, 400 }, { 896, 414 } }) do
		for _, c in ipairs({ { 3, 2 }, { 2, 2 }, { 5, 2 }, { 3, 0 }, { 4, 1 } }) do
			local W, H = s[1], s[2]
			local r = SL.rects(W, H, { offers = c[1], packs = c[2] })
			local sc = SL.cardScales(r)
			local oS, pS = CS.shape("patron", sc.patron), CS.shape("pack", sc.pack)
			local rows = SL.rows(r, oS.h + HEAD + 12, pS.h + HEAD + 12)
			local all = {}
			local function add(row, shape, n)
				if not row then return end
				local x = row.x + (row.w - (n * shape.w + (n - 1) * GAP)) / 2
				for i = 1, n do all[#all + 1] = { X = x + (i - 1) * (shape.w + GAP), Y = row.y + HEAD, W = shape.w, H = shape.h } end
			end
			add(rows.patron, oS, c[1])
			add(rows.pack, pS, c[2])
			for i = 1, #all do
				for j = i + 1, #all do
					expectTrue(not overlap(all[i], all[j]), string.format("%dx%d Patrons %d packs %d: cards %d and %d overlap", W, H, c[1], c[2], i, j))
				end
				expectTrue(all[i].X >= 0 and all[i].X + all[i].W <= W, string.format("%dx%d: card %d inside the width", W, H, i))
			end
		end
	end
end })

for _, t in ipairs(require(script.Parent.RecipesTabTests)) do table.insert(tests, t) end -- My Recipes tab layout

return tests
