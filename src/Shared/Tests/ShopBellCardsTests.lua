-- Counter props never hide behind the dealt cards: at 1920x1080, 1280x720 and a compact 800x450 window, with 3 and 4 Patron offers and
-- 0 to 2 packs, the Reroll bell and the Haggle ledger (the props themselves, from the same ShopSceneLayout.rects the live screen uses)
-- do not overlap any offer card or its price plate.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine

local SIZES = { { 1920, 1080 }, { 1280, 720 }, { 800, 450 } }
local COUNTS = { { 3, 0 }, { 3, 2 }, { 4, 0 }, { 4, 2 } }

local function overlap(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

table.insert(tests, { name = "Counter props: the bell and the ledger never sit behind an offer card at 1920x1080, 1280x720 and 800x450 with 3 and 4 offers", fn = function()
	local SL = require(ENGINE.ShopSceneLayout)
	for _, s in ipairs(SIZES) do
		for _, c in ipairs(COUNTS) do
			local W, H = s[1], s[2]
			local tag = string.format("%dx%d offers %d packs %d", W, H, c[1], c[2])
			local r = SL.rects(W, H, { offers = c[1], packs = c[2] })
			if r.props then
				for _, pn in ipairs({ "bell", "ledger" }) do
					local p = r.props[pn]
					if p then
						for i, o in ipairs(r.offers) do
							expectTrue(not overlap(p, { x = o.x, y = o.y, w = o.w, h = o.h + SL.SHORT_PILL }), tag .. ": " .. pn .. " overlaps Patron " .. i)
						end
						for i, o in ipairs(r.packs) do
							expectTrue(not overlap(p, { x = o.x, y = o.y, w = o.w, h = o.h + SL.SHORT_PILL }), tag .. ": " .. pn .. " overlaps pack " .. i)
						end
					end
				end
			end
		end
	end
end })

table.insert(tests, { name = "Patron name size: the largest of 16 to 14 where every word fits whole, never below 14, wraps at spaces", fn = function()
	local Spec = require(ENGINE.PatronCardSpec)
	expectTrue(Spec.fitNameSize("Cook", 150, 38) == 16, "a short name keeps 16")
	local size = Spec.fitNameSize("Lighthouse Keeper", 110, 38)
	expectTrue(size >= 14 and size <= 16, "Lighthouse Keeper in range, got " .. size)
	expectTrue(Spec.estimateWidth("Lighthouse", size) <= 110, "the longest word fits whole at the chosen size")
	expectTrue(Spec.fitNameSize("Lighthouse Keeper", 60, 38) == 15, "nothing fits: the floor, 15")
	-- a measure function replaces the estimate (TextService on the client)
	expectTrue(Spec.fitNameSize("Ab", 100, 38, function(t, sz) return 60 * (sz - 14) end) == 15, "measured widths pick the size that fits")
end })

return tests
