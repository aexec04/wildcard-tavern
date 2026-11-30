-- Panel clicks never close a panel: an outside click must land on none of the panel bodies, and a shielded backdrop always gets Active back.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine

table.insert(tests, { name = "Popup dismiss: a click inside a panel rect is never outside, one on the dark area is", fn = function()
	local R = require(ENGINE.PopupDismissRules)
	local panel = { x = 100, y = 80, w = 800, h = 560 }
	local strip = { x = 50, y = 3, w = 900, h = 60 }
	expectTrue(R.landsOutside(300, 600, { panel }) == false, "(300,600) is inside the panel")
	expectTrue(R.landsOutside(300, 600, { strip }) == true, "a click below the strip rect is outside it")
	expectTrue(R.landsOutside(20, 20, { panel, strip }) == true, "the dark corner is outside")
	expectTrue(R.landsOutside(500, 30, { panel, strip }) == false, "the tab strip is part of the panel")
	expectTrue(R.landsOutside(500, 100, {}) == true, "no panel rects: nothing to hit")
	expectTrue(R.landsOutside(500, 650, { panel }, { 36 }) == false, "a pointer that includes the GUI inset is still read as inside")
	expectTrue(R.landsOutside(nil, nil, { panel }) == true, "no pointer means the registered handler decides")
end })

table.insert(tests, { name = "Popup backdrops: popIn restores Active for every shielded Frame backdrop, even after a watchdog switched it off", fn = function()
	local P = require(ENGINE.PopupRules)
	expectTrue(P.restoreActive("LegendBackdrop", "Frame", false) == true, "Frame backdrop that was released")
	expectTrue(P.restoreActive("ShopBackdrop", "Frame", false) == true or P.shouldShield("ShopBackdrop") == false, "shield list decides")
	expectTrue(P.restoreActive("DeckTrackerBackdrop", "Frame", false) == false, "DeckTrackerBackdrop is skipped on purpose")
	expectTrue(P.restoreActive("Counter", "Frame", false) == false, "a non popup keeps its own value")
	expectTrue(P.restoreActive("Anything", "Frame", true) == true, "an Active frame stays Active")
end })

table.insert(tests, { name = "Popup dismiss: the live handler checks the pointer against the panel bodies, and popIn uses restoreActive", fn = function()
	if not io then return end
	local function read(p) local f = io.open(p, "r"); if not f then return nil end local s = f:read("a"); f:close(); return s end
	local pd = read("src/Client/PopupDismiss.lua")
	expectTrue(pd and pd:find("Rules.landsOutside", 1, true) and pd:find("outside(entry, obj, input)", 1, true), "PopupDismiss.outside reads the pointer")
	local vh = read("src/Client/VisualHelpers.lua")
	expectTrue(vh and vh:find("restoreActive", 1, true), "popIn and popOut remember a shielded backdrop as Active")
end })

return tests
