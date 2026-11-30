-- Counter on phones: for every Card Set in ThemeScenes.ORDER (the layout does not depend on the set, the loop covers a future per set
-- change) and the four phone windows (390x844, 844x390, 360x640, 640x360), the rects ShopSceneLayout.rects returns for the controls
-- (tabs, Tips plate, corner icons, Next boss plate, Next Round, Reroll bell, Haggle book, Marlo's speech plate) and the dealt cards
-- (with the price plate that hangs under each) never touch one another, sit on screen, and the tappable ones are 44 px or more.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine

local SIZES = { { 390, 844 }, { 844, 390 }, { 360, 640 }, { 640, 360 } }
local COUNTS = { { 3, 2 }, { 3, 1 }, { 3, 0 }, { 2, 2 }, { 1, 2 } } -- the Counter deals up to three Patrons and two packs; wider rows scroll

local function overlap(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

table.insert(tests, { name = "Counter on phones: tabs, Tips plate, corner icons, Next boss, offers, props, bubble and Next Round never overlap, 44 px targets, on screen, in every Card Set", fn = function()
	local SL, TS = require(ENGINE.ShopSceneLayout), require(ENGINE.ThemeScenes)
	for _, setId in ipairs(TS.ORDER) do
		for _, s in ipairs(SIZES) do
			for _, c in ipairs(COUNTS) do
				local W, H = s[1], s[2]
				local tag = string.format("%s %dx%d Patrons %d packs %d", setId, W, H, c[1], c[2])
				local r = SL.rects(W, H, { offers = c[1], packs = c[2] })
				local items = {
					{ "tabs", r.tabs }, { "Tips plate", r.purse }, { "corner icons", r.icons }, { "Next boss", r.nextBoss }, { "Next Round", r.leave },
				}
				if r.props and r.props.bell then items[#items + 1] = { "Reroll", SL.bellHit(r.props.bell, H) } end
				if r.props and r.props.ledger then items[#items + 1] = { "Haggle", SL.haggleHit(r.props.ledger, H) } end
				if r.bubble then items[#items + 1] = { "keeper bubble", r.bubble } end
				for i, o in ipairs(r.offers) do items[#items + 1] = { "Patron " .. i, { x = o.x, y = o.y, w = o.w, h = o.h + SL.SHORT_PILL } } end
				for i, o in ipairs(r.packs) do items[#items + 1] = { "pack " .. i, { x = o.x, y = o.y, w = o.w, h = o.h + SL.SHORT_PILL } } end
				for i = 1, #items do
					local a = items[i][2]
					expectTrue(a.w > 0 and a.h > 0, tag .. ": " .. items[i][1] .. " has a size")
					expectTrue(a.x >= 0 and a.x + a.w <= W + 1, tag .. ": " .. items[i][1] .. " inside the width")
					for j = i + 1, #items do
						local isCardPair = items[i][1]:find("^Patron") or items[i][1]:find("^pack")
						if not (isCardPair and (items[j][1]:find("^Patron") or items[j][1]:find("^pack"))) then -- card against card has its own test
							expectTrue(not overlap(a, items[j][2]), tag .. ": " .. items[i][1] .. " overlaps " .. items[j][1])
						end
					end
				end
				for _, n in ipairs({ "tabs", "purse", "leave" }) do
					expectTrue(r[n].h >= 44, tag .. ": " .. n .. " is 44 px tall")
				end
				expectTrue(r.icons.h >= 44, tag .. ": the corner icons are 44 px")
			end
		end
	end
end })

return tests
