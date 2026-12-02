-- Corner toasts on the Choice screens ("Unlocked: <Patron>" over "Choose a blessing"): built from the same functions the live UI uses
-- (Engine/CornerToastRules.plan and slot for the toast, Engine/ChoiceSceneLayout.fit and rects for the title plate and cards, the numbers
-- ChoicePanel.fit lays the panel out with). At every size a toast either keeps 8 px clear of the title plate, the card row and the top
-- bar, or waits (maxVisible 0) until the Choice screen closes.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine
local Rules = require(ENGINE.CornerToastRules)
local Layout = require(ENGINE.ChoiceSceneLayout)

local SIZES = { { 1920, 1080 }, { 1404, 1080 }, { 991, 762 }, { 1280, 720 }, { 844, 390 }, { 390, 844 } }

table.insert(tests, { name = "Toast choice clear: at six sizes a toast keeps 8 px off the title plate, the cards and the top bar, or waits for the Choice screen to close", fn = function()
	local shown, held = 0, 0
	for _, s in ipairs(SIZES) do
		for _, across in ipairs({ 3, 4 }) do
			local w, h = s[1], s[2]
			local plan = Rules.forChoice(w, h, Rules.plan("choice"), across)
			local clear, R, slot = Rules.choiceClear(w, h, Rules.plan("choice"), across)
			local tag = w .. "x" .. h .. " across " .. across
			expectTrue((plan.maxVisible == 0) == (not clear), tag .. ": the plan holds the toast exactly when it would not clear")
			if plan.maxVisible > 0 then
				shown = shown + 1
				expectTrue(slot.y >= 66 + 8, tag .. ": 8 px under the top bar (corner buttons end at y 66)")
				expectTrue(slot.x >= 0 and slot.x + slot.w <= w and slot.y + slot.h <= h, tag .. ": on screen")
				for name, r in pairs({ header = R.header, body = R.body }) do
					expectTrue(Rules.rectsClear(slot, r, 8), tag .. ": the toast is 8 px clear of the " .. name)
				end
			else
				held = held + 1
			end
		end
	end
	expectTrue(shown > 0 and held > 0, "both outcomes are exercised (shown " .. shown .. ", held " .. held .. ")")
end })

table.insert(tests, { name = "Toast choice clear: the reported case (a window about 991x762, toast column over the title plate) is held, a wide screen shows it", fn = function()
	local narrow = Rules.forChoice(991, 762, Rules.plan("choice"), 3)
	expectTrue(narrow.maxVisible == 0, "991x762: the toast would sit on the title plate, so it waits")
	local R = Layout.rects(991, 762, 3)
	local slot = Rules.slot(991, 762, Rules.plan("choice"), 1)
	expectTrue(not Rules.rectsClear(slot, R.header, 8), "and the plain slot really does overlap the plate there")
	for _, s in ipairs({ { 1920, 1080 }, { 1404, 1080 } }) do
		expectTrue(Rules.forChoice(s[1], s[2], Rules.plan("choice"), 3).maxVisible == 1, s[1] .. "x" .. s[2] .. ": the toast shows in the top right lane")
	end
end })

table.insert(tests, { name = "Toast choice clear: a toast already up when the Choice screen opens goes back to waiting, and comes back after", fn = function()
	local stack = Rules.new()
	stack:push({ id = "u1", group = "unlock", rows = { "Nest Egg" } }, 0)
	stack:tick(0.1, 1)
	expectTrue(#stack.visible == 1, "showing")
	stack:tick(0.2, 0)
	expectTrue(#stack.visible == 0 and #stack.pending == 1, "held at once, not after the reading minimum")
	stack:tick(0.3, 1)
	expectTrue(#stack.visible == 1, "shown again when the screen closes")
end })

table.insert(tests, { name = "Toast choice clear: ChoicePanel sizes itself with the shared fit, and CornerToast uses the same rects", fn = function()
	if not (io and io.open) then return end
	local function read(p) local f = assert(io.open(p, "r")) local t = f:read("*a") f:close() return t end
	expectTrue(read("src/Client/ChoicePanel.lua"):find("Layout.fit(size.X, size.Y, across)", 1, true) ~= nil, "ChoicePanel.fit calls ChoiceSceneLayout.fit")
	expectTrue(read("src/Client/CornerToast.lua"):find("Rules.forChoice(w, h, plan, choiceAcross)", 1, true) ~= nil, "CornerToast applies forChoice on the choice screen")
	local scale, compact, cardH = Layout.fit(1280, 720, 3)
	expectTrue(math.abs(scale - 1.2) < 1e-9 and not compact and cardH == 300, "1280x720 scales to the 1.2 cap with full cards")
	local s2, c2 = Layout.fit(844, 390, 3)
	expectTrue(c2 and s2 < 1, "844x390 goes compact")
end })

return tests
