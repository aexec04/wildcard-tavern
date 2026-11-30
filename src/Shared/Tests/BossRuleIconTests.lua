-- Boss rule icons (Engine/BossRuleIcons): every boss rule has an icon slot keyed by its id (painted art map, else a drawn badge), one kind
-- line at 16 px that is 7:1 on every Card Set plate, and the badge plus line fit 1920x1080, 1280x720, 844x390 and 390x844.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end

local ENGINE = script.Parent.Parent.Engine

table.insert(tests, { name = "Boss rule icons: every boss rule resolves to a painted icon or a drawn badge inside the square at 7:1, never a placeholder", fn = function()
	local Icons = require(ENGINE.BossRuleIcons)
	local BossRounds = require(ENGINE.BossRounds)
	local CS = require(ENGINE.CosmeticSets)
	local n = 0
	for _, def in ipairs(BossRounds.Definitions) do
		n = n + 1
		local res = Icons.resolve({ getImageId = function() return nil end }, def.id)
		expectTrue(res and res.kind == "shapes" and #res.shapes >= 2, def.id .. " draws a vector badge when no art id exists")
		for i, s in ipairs(res.shapes) do
			expectTrue(s.kind == "rect" or s.kind == "round", def.id .. " shape " .. i .. " is a rect or a circle")
			expectTrue(s.x >= 0 and s.y >= 0 and s.x + s.w <= 1 and s.y + s.h <= 1, def.id .. " shape " .. i .. " sits inside the icon square")
			expectTrue(CS.contrastRatio(s.color, Icons.PLATE) >= Icons.MIN_CONTRAST, def.id .. " shape " .. i .. " reads at 7:1 on the plate")
		end
		local art = Icons.resolve({ getImageId = function(cat, key) return (cat == Icons.CATEGORY and key == def.id) and "rbxassetid://1" or nil end }, def.id)
		expectTrue(art and art.kind == "art" and art.id == "rbxassetid://1", def.id .. " uses the painted icon once the art map has an id")
	end
	expectTrue(n >= 40, "walked every boss rule, saw " .. n)
	expectTrue(Icons.resolve(nil, "no_such_boss") == nil and Icons.shapes(nil) == nil, "an unknown rule has no icon")
	local ContentArt = require(ENGINE.ContentArt)
	expectTrue(ContentArt.boss_rule_icons ~= nil, "the art map is registered in ContentArt")
	for key in pairs(ContentArt.boss_rule_icons) do expectTrue(BossRounds.getById(key) ~= nil, "art key " .. key .. " is a real boss rule") end
	-- the three Nights 7 to 12 rules keep their hand drawn glyphs
	for _, id in ipairs({ "frozen_hand", "quiet_tavern", "short_table" }) do
		expectTrue(Icons.shapes(id) == require(ENGINE.BossRuleGlyphs).get(id).shapes, id .. " keeps its own glyph")
	end
end })

table.insert(tests, { name = "Boss rule icons: each rule line is one kind line of 60 characters or less, 16 px ink 7:1 on every Card Set plate", fn = function()
	local Icons = require(ENGINE.BossRuleIcons)
	local BossRounds = require(ENGINE.BossRounds)
	local CS = require(ENGINE.CosmeticSets)
	local sets = require(ENGINE.ThemeScenes).ORDER
	expectTrue(Icons.LINE_SIZE == 16, "the line is 16 px")
	for _, def in ipairs(BossRounds.Definitions) do
		local line = Icons.line(def.id)
		expectTrue(#line > 0 and #line <= Icons.LINE_MAX, def.id .. " line is 1 to 60 characters")
		expectTrue(not line:find("\n") and not line:find("\226\128\148") and not line:find("%-%-"), def.id .. " line is one plain line")
	end
	local seen = 0
	for _, setId in ipairs(sets) do
		local st = Icons.lineStyle(setId)
		seen = seen + 1
		expectTrue(CS.contrastRatio(st.ink, st.plate) >= 7, setId .. " line ink is 7:1 on its plate, got " .. string.format("%.1f", CS.contrastRatio(st.ink, st.plate)))
		local e = Icons.edgeOf(setId)
		expectTrue(type(e) == "table" and #e == 3, setId .. " has a badge edge colour")
	end
	expectTrue(seen >= 14, "walked every Card Set, saw " .. seen)
end })

table.insert(tests, { name = "Boss rule icons: badge and line fit 1920x1080, 1280x720, 844x390 and 390x844 for every rule, and the chip tap line fits too", fn = function()
	local Icons = require(ENGINE.BossRuleIcons)
	local BossRounds = require(ENGINE.BossRounds)
	local M = require(ENGINE.Gameplay2Moments)
	for _, sz in ipairs({ { 1920, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 } }) do
		local w, h = sz[1], sz[2]
		local plateW = math.min(w - 16, 520) -- the intro plate is at most 520 wide and never wider than the screen
		for _, def in ipairs(BossRounds.Definitions) do
			local line = Icons.line(def.id)
			local L = Icons.lineRect(plateW, h, line, 44)
			expectTrue(L.icon.w >= 24 and L.icon.x >= 0 and L.icon.x + L.icon.w <= L.plate.w, def.id .. " badge inside the plate at " .. w)
			expectTrue(L.text.x >= L.icon.x + L.icon.w, def.id .. " line starts after the badge at " .. w)
			expectTrue(L.text.x + L.text.w <= L.plate.w and L.text.y >= 0 and L.text.y + L.text.h <= L.plate.h, def.id .. " line inside the plate at " .. w)
			expectTrue(L.plate.h <= h and L.plate.w <= w, def.id .. " plate fits the screen at " .. w .. "x" .. h)
			expectTrue(L.lines <= 3, def.id .. " wraps to 3 lines or fewer at " .. w)
			local t = M.tapRects({ x = w - 60, y = math.floor(h * 0.4), w = 120, h = 36 }, w, h, M.tapLine(def.description))
			expectTrue(t.tip.x >= 0 and t.tip.x + t.tip.w <= w and t.tip.y >= 0 and t.tip.y + t.tip.h <= h, def.id .. " tap line on screen at " .. w .. "x" .. h)
			expectTrue(t.hit.h >= 44 and t.hit.w >= 44, def.id .. " tap target 44 px at " .. w)
		end
	end
end })

table.insert(tests, { name = "Boss rule icons: the Round Select Boss name plate keeps the badge clear of the name, two lines or fewer, on the full and compact cards", fn = function()
	local Icons = require(ENGINE.BossRuleIcons)
	local BossRounds = require(ENGINE.BossRounds)
	local RSL = require(ENGINE.RoundSelectLayout)
	for _, cw in ipairs({ 340, RSL.CW_C }) do
		local plateW = cw - 16
		for _, def in ipairs(BossRounds.Definitions) do
			local R = Icons.nameRect(plateW, def.name)
			expectTrue(R.icon.x >= 0 and R.icon.x + R.icon.w <= R.text.x, def.id .. " badge clear of the name at card " .. cw)
			expectTrue(R.text.x + R.text.w <= plateW + 1, def.id .. " name inside the plate at card " .. cw)
			expectTrue(R.lines <= 2, def.id .. " name fits two lines at card " .. cw .. ", got " .. R.lines)
			expectTrue(R.icon.w >= 44, "badge is 44 px")
		end
	end
end })

table.insert(tests, { name = "Boss rule chip: the compact chip takes 15 px words whenever the plate slot holds them (1920x1080, 1506x711, 1280x720 are never 12 px)", fn = function()
	local L = require(ENGINE.Gameplay2Layout)
	local M = require(ENGINE.Gameplay2Moments)
	local BR = require(ENGINE.BossRounds)
	local seen15 = false
	for _, sz in ipairs({ { 1920, 1080 }, { 1506, 711 }, { 1280, 720 }, { 1024, 768 }, { 800, 450 } }) do
		local r = L.rects(sz[1], sz[2])
		for _, def in ipairs(BR.Definitions) do
			local chip = M.ruleChip(r, sz[1], sz[2], def.name, def.description)
			expectTrue(chip and chip.size >= 12, def.id .. " chip words at " .. sz[1] .. "x" .. sz[2])
			if chip.compact and chip.size >= 15 then seen15 = true end
			if chip.compact and sz[1] >= 1280 then expectTrue(chip.size >= 15 or chip.rect.w < #chip.text * 15 * M.CHIP_CHAR_W, def.id .. " 15 px when it fits at " .. sz[1]) end
		end
	end
	expectTrue(seen15, "some compact chip reaches 15 px")
end })

return tests
