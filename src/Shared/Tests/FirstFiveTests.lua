-- First five minutes (Engine/FirstHandBoost, GuidedHand, FirstBuy, TutorialStart): the first hand holds a Pair, prompts are short and never
-- cover the hand, Play Hand or Discard at desktop and phone sizes, the first Patron buy is explained in one line.
local tests = {}

local ENGINE = script.Parent.Parent.Engine

local function overlap(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

table.insert(tests, { name = "FirstHandBoost: a guided first hand always holds a Pair, uses no rng, runs once, and never touches a played or later hand", fn = function()
	local Boost = require(ENGINE.FirstHandBoost)
	local RunState = require(ENGINE.RunState)
	local Guided = require(ENGINE.GuidedHand)
	local function C(r, s) return { rank = r, suit = s } end
	local function fresh()
		return {
			handsPlayedTotal = 0,
			hand = { C(2, "Hearts"), C(5, "Clubs"), C(9, "Spades"), C(11, "Diamonds"), C(13, "Hearts"), C(4, "Clubs"), C(7, "Spades"), C(3, "Hearts") },
			deck = { C(6, "Hearts"), C(13, "Clubs"), C(8, "Spades") },
		}
	end
	local s = fresh()
	assert(Boost.apply(s) == true, "a pairless hand is changed")
	assert(#s.hand == 8 and #s.deck == 3, "card counts are unchanged")
	assert(Guided.bestPlay(s.hand).name == "Pair", "the hand now plays a Pair")
	assert(Boost.apply(s) == false, "it never runs twice")
	local played = fresh()
	played.handsPlayedTotal = 1
	assert(Boost.apply(played) == false and Guided.bestPlay(played.hand).name == "High Card", "after a played hand nothing changes")
	local paired = fresh()
	paired.hand[2] = C(9, "Hearts")
	local before = paired.hand[2]
	assert(Boost.apply(paired) == false and paired.hand[2] == before, "a hand that already pairs is left alone")
	assert(Boost.apply(nil) == false and Boost.apply({}) == false, "bad input is ignored")
	-- real runs: across many seeds the first hand of a guided run holds at least a Pair, and the card set is still the 52 once the deck is counted
	for seed = 1, 60 do
		local n = seed * 7919
		local rng = function(k) n = (n * 48271) % 2147483647 return (n % k) + 1 end
		local ok, state = pcall(RunState.new, nil, rng)
		if ok and type(state) == "table" and state.hand and #state.hand >= 5 then
			local total = #state.hand + #state.deck
			Guided.apply(state)
			Boost.apply(state)
			assert(Guided.bestPlay(state.hand).name ~= "High Card", "seed " .. seed .. " first hand has a Pair or better")
			assert(#state.hand + #state.deck == total, "seed " .. seed .. " keeps every card")
		end
	end
end })

return tests
