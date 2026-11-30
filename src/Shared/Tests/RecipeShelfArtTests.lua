-- Recipe shelf painted art: the four ids exist as real asset ids and the shelf art map is registered in ContentArt.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine

table.insert(tests, { name = "Recipe shelf art: card face, seal, broken seal and board have asset ids and are registered in ContentArt", fn = function()
	local Art = require(ENGINE.RecipeShelfArt)
	for _, k in ipairs({ "recipe_card_face", "recipe_seal", "recipe_seal_broken", "recipe_shelf_board" }) do
		expectTrue(type(Art[k]) == "string" and Art[k]:match("^rbxassetid://%d+$") ~= nil, k .. " has an rbxassetid")
	end
	local CA = require(ENGINE.ContentArt)
	expectTrue(CA.recipe_shelf == Art, "ContentArt.recipe_shelf is the shelf art map")
end })

return tests
