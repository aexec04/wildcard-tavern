-- My Recipes tab layout: the banner, the Tips plate, the tabs, the Recipe box chip and the info panel (built from Engine/RecipesTabLayout, the
-- SAME function Client/Shop uses) never touch one another and stay on screen at 1920x1080, 1280x720, 844x390 and 390x844. The empty line
-- sits INSIDE the panel, every text is 15 px or more. Registered at the end of ShopCounterOverlapTests.lua. Returns a list of { name, fn }.
local tests = {}

local function ok(v, msg) if not v then error(msg or "expected true", 2) end end

local ENGINE = script.Parent.Parent.Engine
local SIZES = { { 1920, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 } }
local GAP = 4 -- clear space the test wants between two plates

local function apart(a, b, gap) -- true when the two rects are at least `gap` px from each other
	return a.x + a.w + gap <= b.x or b.x + b.w + gap <= a.x or a.y + a.h + gap <= b.y or b.y + b.h + gap <= a.y
end
local function inside(r, area) return r.x >= area.x and r.y >= area.y and r.x + r.w <= area.x + area.w and r.y + r.h <= area.y + area.h end

local function views()
	local RT = require(ENGINE.RecipeTray)
	local out = {}
	out.empty = RT.view({ houseRecipeInventory = {}, recipeSlotLimit = 2 }, { mode = "shop" })
	local first = require(ENGINE.Recipes).HouseRecipes[1]
	out.held = RT.view({ houseRecipeInventory = { first.id }, recipeSlotLimit = 2 }, { mode = "shop" })
	return out, RT
end

table.insert(tests, { name = "My Recipes layout: banner, Tips plate, Recipe box chip and info panel never touch, all on screen, at four sizes", fn = function()
	local L = require(ENGINE.RecipesTabLayout)
	local vs, RT = views()
	for name, view in pairs(vs) do
		for _, sz in ipairs(SIZES) do
			for _, noMarlo in ipairs({ false, true }) do
				for _, chipText in ipairs({ "Recipe box: 0/2", "Recipe box: 2/2 (full)" }) do
					local lay = L.compute(sz[1], sz[2], view, { chipText = chipText, noMarlo = noMarlo, room = true })
					local tag = name .. " " .. sz[1] .. "x" .. sz[2] .. (noMarlo and " noMarlo" or "")
					for k, r in pairs({ banner = lay.banner, tips = lay.purse, tabs = lay.tabs, chip = lay.chip, panel = lay.panel }) do
						ok(inside(r, lay.screen), k .. " on screen " .. tag)
					end
					local plates = { banner = lay.banner, tips = lay.purse, chip = lay.chip, panel = lay.panel, tabs = lay.tabs }
					local order = { "banner", "tips", "tabs", "chip", "panel" }
					for i = 1, #order do
						for j = i + 1, #order do
							ok(apart(plates[order[i]], plates[order[j]], GAP), order[i] .. " and " .. order[j] .. " touch " .. tag)
						end
					end
					ok(lay.chip.y >= lay.purse.y + lay.purse.h + GAP, "chip on its own row under the Tips plate " .. tag)
					ok(lay.panel.y >= lay.banner.y + lay.banner.h + GAP, "panel below the banner " .. tag)
					ok(lay.panel.y >= lay.chip.y + lay.chip.h + GAP, "panel below the chip " .. tag)
					-- the corner icons (fixed top left) stay clear of the chip and the panel too
					ok(apart(lay.icons, lay.chip, GAP) and apart(lay.icons, lay.panel, GAP), "corner icons clear of chip and panel " .. tag)
					-- rows inside the padded panel; the empty line is one of them
					local rows = lay.rows
					local whole = { x = 0, y = 0, w = lay.panel.w, h = lay.panel.h }
					for _, key in ipairs({ "title", "explain", "last", "empty" }) do
						if rows[key] then
							ok(inside(rows[key], whole), key .. " inside the panel " .. tag)
							ok(rows[key].x >= 12 and rows[key].x + rows[key].w <= whole.w - 12, key .. " has 12 px padding " .. tag)
							ok(rows[key].y + rows[key].h <= whole.h - 12, key .. " keeps the bottom padding " .. tag)
						end
					end
					ok((rows.empty ~= nil) == (view.empty ~= nil), "the empty line is in the panel exactly when the box is empty " .. tag)
					ok((rows.title.y + rows.title.h <= rows.explain.y and rows.explain.y + rows.explain.h <= rows.last.y), "rows stack " .. tag)
					if rows.empty then ok(rows.last.y + rows.last.h <= rows.empty.y, "empty line under the last-used line " .. tag) end
				end
			end
		end
	end
	ok(RT.HEAD_TEXT >= 15 and L.TEXT >= 15 and RT.HEAD_TITLE_SIZE >= 15, "info panel text is 15 px or more")
	ok(L.CHIP_H >= 30, "chip is tall enough for 15 px text")
end })

table.insert(tests, { name = "My Recipes: the drawn panel is the layout panel, empty line inside it, no label under 15 px (FakeGui)", fn = function()
	if not (io and io.open) then return end
	local f = io.open("src/Client/RecipeCards.lua", "r")
	if not f then return end
	f:close()
	local FakeGui = require(script.Parent.FakeGui)
	local env = FakeGui.env({})
	local RecipeCards = FakeGui.load("src/Client/RecipeCards.lua", env)
	local vs, RT = views()
	local L = require(ENGINE.RecipesTabLayout)
	for _, sz in ipairs(SIZES) do
		local lay = L.compute(sz[1], sz[2], vs.empty, { chipText = "Recipe box: 0/2", noMarlo = false, room = true })
		local host = FakeGui.new("Frame")
		local box = RecipeCards.build(host, vs.empty, { Rules = RT, width = lay.listW, z = 7 })
		local head = box:FindFirstChild("Header")
		ok(head ~= nil, "header drawn")
		ok(head.Size.X.Offset == lay.panel.w and head.Size.Y.Offset == lay.panel.h, "drawn panel is the layout panel at " .. sz[1] .. "x" .. sz[2])
		local empty = head:FindFirstChild("Empty")
		ok(empty ~= nil and empty.Text == RT.emptyLine, "empty line is a child of the panel")
		ok(box:FindFirstChild("Empty") == nil, "no stray empty line outside the panel")
		for _, d in ipairs(head:GetDescendants()) do
			if d.ClassName == "TextLabel" then
				ok(d.TextSize >= 15, d.Name .. " is 15 px or more")
				ok(d.Position.Y.Offset + d.Size.Y.Offset <= head.Size.Y.Offset - 12, d.Name .. " inside the panel padding")
			end
		end
	end
end })

return tests
