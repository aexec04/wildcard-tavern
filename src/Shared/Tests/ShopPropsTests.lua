-- Counter props sheets (Engine/ThemeScenes.shopPropsId): every Card Set resolves a props sheet (its own or the classic fallback),
-- and the four crops the sheets share are all defined for the book and the bell.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end

local ENGINE = script.Parent.Parent.Engine

table.insert(tests, { name = "Shop props: every Card Set resolves a props sheet and the bell and book crops exist", fn = function()
	local TS = require(ENGINE.ThemeScenes)
	local Layout = require(ENGINE.ShopSceneLayout)
	for _, id in ipairs(TS.ORDER) do
		local sheet = TS.shopPropsId(id)
		expectTrue(sheet ~= nil, id .. " resolves a props sheet")
	end
	expectTrue(Layout.PROP_CROP.bell ~= nil and Layout.PROP_CROP.ledger ~= nil, "bell and ledger crops are defined")
end })

return tests
