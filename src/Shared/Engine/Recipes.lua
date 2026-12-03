--[[
	Recipes.lua
	Our equivalent of one-shot "consumable" cards. Split into three kitchen-
	themed categories (see the "Feature Expansion Plan" project doc for the
	full naming rationale):

		House Recipes  -- modify the actual cards in your hand (Garnishes/
		                  Specials/rank/suit changes, deck trims, etc.)
		Menu Recipes    -- permanently level up ONE poker hand type (raises
		                  its Scoring.HandBase numbers via Scoring.HandLevelGrowth)
		Secret Recipes  -- rarer, higher-risk/higher-reward effects

	ENGINE-ONLY IN THIS PASS: these are fully implemented and unit-tested,
	but nothing in the shop/UI grants or lets a player "use" one yet --
	that's the next pass (see the design doc's Phase 1b). RunState already
	exposes RunState.useHouseRecipe/useMenuRecipe/useSecretRecipe below so
	the wiring, once it exists client-side, is a thin UI layer on top of
	logic that's already written and tested.

	Every `apply` function takes (state, opts) and returns true/message on
	success or false/message on failure. opts fields vary by recipe (see
	each one's comment); cardIndices are 1-based indices into state.hand,
	same convention as RunState.playHand/discard.
]]

local Card = require(script.Parent.Card)
local Scoring = require(script.Parent.Scoring)

local Recipes = {}

local function cardsAt(state, indices)
	local cards = {}
	for _, i in ipairs(indices or {}) do
		local card = state.hand[i]
		if not card then
			return nil
		end
		table.insert(cards, card)
	end
	return cards
end

-- Patrons a Special may be written over. A Patron holding a Reserved Special carries an extra seat, so a recipe that swaps
-- its Special for another one would shrink the table below the Patrons sitting at it (RunEvents' Traveling Patron skips them too).
local function unreservedPatrons(state)
	local out = {}
	for _, patron in ipairs(state.ownedPatrons) do
		if (state.ownedPatronSpecials or {})[patron.id] ~= "reserved" then
			out[#out + 1] = patron
		end
	end
	return out
end

local function randomChoice(list, rng)
	rng = rng or math.random
	return list[rng(#list)]
end

-- ===== House Recipes (card-modifying) =====

Recipes.HouseRecipes = {
	{
		id = "sugar_rush", name = "Sugar Rush", icon = "🍬", price = 3,
		cardCount = { min = 1, max = 2 },
		description = "Adds a Sweet Garnish (+30 Chips) to up to 2 selected cards.",
		flavorText = "A sprinkle of sugar makes any card sweeter.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards < 1 or #cards > 2 then
				return false, "Select 1-2 cards"
			end
			for _, card in ipairs(cards) do
				card.garnish = "sweet"
			end
			return true, "Sweetened up!"
		end,
	},
	{
		id = "spice_rack", name = "Spice Rack", icon = "🌶️", price = 3,
		cardCount = { min = 1, max = 2 },
		description = "Adds a Zesty Garnish (+4 Mult) to up to 2 selected cards.",
		flavorText = "Just a pinch of pepper and the table wakes up.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards < 1 or #cards > 2 then
				return false, "Select 1-2 cards"
			end
			for _, card in ipairs(cards) do
				card.garnish = "zesty"
			end
			return true, "Zested up!"
		end,
	},
	{
		id = "house_blend_order", name = "House Blend Order", icon = "🧃", price = 4,
		cardCount = { min = 1, max = 1 },
		description = "Adds House Blend (counts as every suit) to 1 selected card.",
		flavorText = "A little of every flavor, poured into one cup.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].garnish = "houseBlend"
			return true, "Now counts as every suit."
		end,
	},
	{
		id = "cast_iron_order", name = "Cast Iron Order", icon = "🍳", price = 4,
		cardCount = { min = 1, max = 1 },
		description = "Adds an Iron Garnish (x1.5 Mult while held) to 1 selected card.",
		flavorText = "Heavy, sturdy, and it holds the heat.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].garnish = "iron"
			return true, "Cast in iron."
		end,
	},
	{
		id = "candy_order", name = "Candy Order", icon = "🍭", price = 4,
		cardCount = { min = 1, max = 1 },
		description = "Adds a Brittle Garnish (x2 Mult, can shatter) to 1 selected card.",
		flavorText = "Crunchy, dazzling and a little fragile.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].garnish = "brittle"
			return true, "Sweet, but fragile."
		end,
	},
	{
		id = "golden_hour", name = "Golden Hour", icon = "🌟", price = 5,
		cardCount = { min = 1, max = 1 },
		description = "Adds a Golden Garnish (earn 3 Tips if held at round end) to 1 selected card.",
		short = "Golden Garnish (3 Tips if held) on 1 card",
		flavorText = "That warm light just before the lanterns come on.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].garnish = "golden"
			return true, "Feeling lucky."
		end,
	},
	{
		id = "house_token_order", name = "House Token Order", icon = "🪙", price = 4,
		cardCount = { min = 1, max = 1 },
		description = "Turns 1 selected card into a House Token (+50 Chips).",
		flavorText = "Good for one free bowl of soup. Or fifty chips.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].garnish = "houseToken"
			return true, "Traded in for a token."
		end,
	},
	{
		id = "upsell", name = "Upsell", icon = "⬆️", price = 3,
		cardCount = { min = 1, max = 2 },
		description = "Raises the rank of up to 2 selected cards by 1 (caps at Ace).",
		flavorText = "Would you like the bigger size? Yes, you would.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards < 1 or #cards > 2 then
				return false, "Select 1-2 cards"
			end
			for _, card in ipairs(cards) do
				card.rank = math.min(14, card.rank + 1)
			end
			return true, "Upgraded!"
		end,
	},
	{
		id = "eighty_six_it", name = "86 It", icon = "🗑️", price = 3,
		cardCount = { min = 1, max = 2 },
		description = "Removes up to 2 selected cards from your deck for good.",
		flavorText = "Off the menu, never to return.",
		apply = function(state, opts)
			local indices = (opts and opts.cardIndices) or {}
			if #indices < 1 or #indices > 2 then
				return false, "Select 1-2 cards"
			end
			-- Remove highest index first so earlier indices stay valid.
			local sorted = {}
			for _, i in ipairs(indices) do
				table.insert(sorted, i)
			end
			table.sort(sorted, function(a, b) return a > b end)
			for _, i in ipairs(sorted) do
				if not state.hand[i] then
					return false, "Invalid selection"
				end
				table.remove(state.hand, i)
			end
			return true, "86'd."
		end,
	},
	{
		id = "copy_the_order", name = "Copy the Order", icon = "📋", price = 6,
		cardCount = { min = 2, max = 2 },
		description = "Select 2 cards, the first becomes a copy of the second.",
		flavorText = "I'll have what they're having.",
		apply = function(state, opts)
			local indices = (opts and opts.cardIndices) or {}
			if #indices ~= 2 then
				return false, "Select exactly 2 cards"
			end
			local from = state.hand[indices[1]]
			local to = state.hand[indices[2]]
			if not from or not to then
				return false, "Invalid selection"
			end
			from.rank, from.suit, from.garnish, from.special, from.stamp =
				to.rank, to.suit, to.garnish, to.special, to.stamp
			return true, "Order copied."
		end,
	},
	{
		id = "suit_swap", name = "Suit Swap", icon = "🔄", price = 4,
		cardCount = { min = 1, max = 3 }, needsSuit = true,
		description = "Converts up to 3 selected cards to a suit of your choice.",
		flavorText = "Same card, new outfit.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			local suit = opts and opts.suit
			if not cards or #cards < 1 or #cards > 3 then
				return false, "Select 1-3 cards"
			end
			if not table.find(Card.Suits, suit) then
				return false, "Pick a valid suit"
			end
			for _, card in ipairs(cards) do
				card.suit = suit
			end
			return true, "Suits swapped."
		end,
	},
	{
		id = "tip_doubler", name = "Tip Doubler", icon = "🎉", price = 5,
		description = "Doubles your current Tips (capped at +20).",
		flavorText = "The jar got shaken and somehow got fuller.",
		apply = function(state)
			local gain = math.min(state.tips, 20)
			state.tips = state.tips + gain
			return true, string.format("+%d Tips!", gain)
		end,
	},
	{
		id = "tabs_on_the_house", name = "Tab's On the House", icon = "🧾", price = 5,
		description = "Earn Tips equal to the total sell value of your Patrons (capped at 50).",
		short = "Earn the sell value of your Patrons (up to 50)",
		flavorText = "The keeper waves away the bill with a grin.",
		apply = function(state)
			local total = 0
			for _, patron in ipairs(state.ownedPatrons) do
				total = total + math.floor(patron.price / 2)
			end
			total = math.min(total, 50)
			state.tips = state.tips + total
			return true, string.format("+%d Tips!", total)
		end,
	},
	{
		id = "new_regular", name = "New Regular", icon = "🙋", price = 8,
		description = "A random Patron joins your table for free (ignores slot price).",
		flavorText = "A new face sits down like they've always been here.",
		apply = function(state, opts, deps)
			local Patrons = deps and deps.Patrons
			if not Patrons then
				return false, "Unavailable"
			end
			if deps.patronSlotLimit and #state.ownedPatrons >= deps.patronSlotLimit then
				return false, "Your table is full, sell a Patron to make room"
			end
			local rng = (opts and opts.rng) or math.random
			local available = {}
			for _, patron in ipairs(Patrons.Definitions) do
				local owned = false
				for _, o in ipairs(state.ownedPatrons) do
					if o.id == patron.id then
						owned = true
						break
					end
				end
				if not owned then
					table.insert(available, patron)
				end
			end
			if #available == 0 then
				return false, "Every Patron is already at your table"
			end
			local picked = randomChoice(available, rng)
			table.insert(state.ownedPatrons, picked)
			return true, picked.name .. " joins your table."
		end,
	},
	{
		id = "second_helping", name = "Second Helping", icon = "🍽️", price = 4,
		description = "Creates a copy of the last House or Menu Recipe you used.",
		flavorText = "There's always room for a little more.",
		apply = function(state, opts, deps)
			-- BUGFIX: only House and Menu Recipes count, matching this
			-- Recipe's own description -- state.lastRecipeUsedCategory
			-- (set by RunState.useRecipe) also tracks Secret Recipe uses,
			-- which must NOT be copyable here. Previously this ignored
			-- category entirely and always inserted into
			-- houseRecipeInventory, which silently created an
			-- unusable/unsellable phantom entry whenever the copied id
			-- actually belonged to Menu (or Secret) Recipes -- permanently
			-- eating one of only 2 shared recipe slots for the rest of the
			-- run. See RunState.useRecipe's BUGFIX comment for the full story.
			if not state.lastRecipeUsedId or (state.lastRecipeUsedCategory ~= "house" and state.lastRecipeUsedCategory ~= "menu") then
				return false, "Nothing to repeat yet"
			end
			-- RECIPE CAP: this is a manual action the player chose to spend
			-- a Recipe on -- unlike the passive Blue/Purple Stamp rewards,
			-- refuse it outright when the box is already full (same shape
			-- as Star Treatment refusing with no Patrons to treat) instead
			-- of silently burning the Recipe for nothing. deps.
			-- totalHeldRecipes already accounts for this Recipe's own
			-- slot freeing up (see RunState.useRecipe).
			if deps and deps.recipeSlotLimit ~= nil and deps.totalHeldRecipes ~= nil
				and deps.totalHeldRecipes >= deps.recipeSlotLimit then
				return false, "Your recipe box is full"
			end
			local targetInventory = state.lastRecipeUsedCategory == "menu" and state.menuRecipeInventory or state.houseRecipeInventory
			table.insert(targetInventory, state.lastRecipeUsedId)
			return true, "Made a second helping."
		end,
	},
	{
		id = "encore_order", name = "Encore, Please", icon = "🔁", price = 6,
		cardCount = { min = 1, max = 1 },
		description = "Adds an Encore Stamp (this card's Garnish, Special or Stamp counts one extra time) to 1 selected card.",
		flavorText = "The crowd shouts for more, so you do it again.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].stamp = "encore"
			return true, "Encore stamped."
		end,
	},
	{
		id = "blue_plate_special", name = "Blue Plate Special", icon = "🟦", price = 5,
		cardCount = { min = 1, max = 1 },
		description = "Adds a Blue Stamp (creates a Menu Recipe for your last-played hand, if held at round end) to 1 selected card.",
		flavorText = "Today's special comes on the nice blue plate.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].stamp = "blue"
			return true, "Blue Plate Special, applied."
		end,
	},
	{
		id = "lucky_ticket", name = "Lucky Ticket", icon = "🍀", price = 5,
		cardCount = { min = 1, max = 1 },
		description = "Adds a Lucky Garnish (chance at bonus Mult, and separately at bonus Tips, when it scores) to 1 selected card.",
		flavorText = "Found under a table. Might be a winner.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].garnish = "lucky"
			return true, "Lucky ticket punched."
		end,
	},
	{
		id = "wipe_the_slate", name = "Wipe the Slate", icon = "🧽", price = 4,
		cardCount = { min = 1, max = 1 },
		description = "Removes any Garnish, Special, and Stamp from 1 selected card.",
		flavorText = "A damp cloth and a fresh start.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].garnish = nil
			cards[1].special = nil
			cards[1].stamp = nil
			return true, "Wiped clean."
		end,
	},
	{
		id = "downsize", name = "Downsize", icon = "⬇️", price = 3,
		cardCount = { min = 1, max = 2 },
		description = "Lowers the rank of up to 2 selected cards by 1 (floors at 2).",
		flavorText = "Smaller plates, same good food.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards < 1 or #cards > 2 then
				return false, "Select 1-2 cards"
			end
			for _, card in ipairs(cards) do
				card.rank = math.max(2, card.rank - 1)
			end
			return true, "Downsized."
		end,
	},
	{
		id = "wildcard_swap", name = "Wildcard Swap", icon = "🎲", price = 4,
		cardCount = { min = 1, max = 1 },
		description = "Changes both the rank and suit of 1 selected card to a random one.",
		flavorText = "Close your eyes and pick a new card.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			local rng = (opts and opts.rng) or math.random
			cards[1].rank = 1 + rng(13) -- rng(13) in [1,13] -> rank in [2,14]
			cards[1].suit = randomChoice(Card.Suits, rng)
			return true, "Anything could happen."
		end,
	},
	{
		id = "well_stocked", name = "Well Stocked", icon = "📦", price = 4,
		description = "Adds 1 random new (plain) card to your deck.",
		flavorText = "One more crate in the pantry.",
		apply = function(state, opts)
			local rng = (opts and opts.rng) or math.random
			local rank = 1 + rng(13) -- rng(13) in [1,13] -> rank in [2,14]
			local suit = randomChoice(Card.Suits, rng)
			table.insert(state.discardPile, Card.new(rank, suit))
			return true, "Delivery's here."
		end,
	},
	{
		id = "sunday_special", name = "Sunday Special", icon = "🥞", price = 4,
		cardCount = { min = 1, max = 1 },
		description = "Adds a random Garnish to 1 selected card.",
		flavorText = "Pancakes with a surprise topping.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			local rng = (opts and opts.rng) or math.random
			local garnishIds = { "sweet", "zesty", "houseBlend", "brittle", "iron", "houseToken", "golden", "lucky" }
			cards[1].garnish = randomChoice(garnishIds, rng)
			return true, "Sunday Special, applied."
		end,
	},
	{
		id = "neighborhood_watch", name = "Neighborhood Watch", icon = "👀", price = 5,
		cardCount = { min = 2, max = 2 },
		description = "Select 2 cards, copies the Stamp from the second onto the first (rank/suit/Garnish/Special untouched).",
		flavorText = "Keeping an eye on what the neighbors have.",
		apply = function(state, opts)
			local indices = (opts and opts.cardIndices) or {}
			if #indices ~= 2 then
				return false, "Select exactly 2 cards"
			end
			local target = state.hand[indices[1]]
			local source = state.hand[indices[2]]
			if not target or not source then
				return false, "Invalid selection"
			end
			target.stamp = source.stamp
			return true, "Stamp copied."
		end,
	},
	{
		id = "silver_service", name = "Silver Service", icon = "🥈", price = 5,
		cardCount = { min = 1, max = 1 },
		description = "Adds a Silver Special (+50 Chips) to 1 selected card.",
		flavorText = "Out comes the polished silver for this one.",
		-- GAP-FILL: every Garnish id and every Stamp id already had a
		-- dedicated House/Secret Recipe granting it deterministically --
		-- Silver/Gold/Rainbow Specials were the one family with NO way to
		-- get a specific one on purpose, only a random pick via Chef's
		-- Special (Secret). This + Gold Standard + Rainbow Sprinkle (both
		-- Secret, below) round the Special family out to match every other
		-- modifier kind. Silver sits here in House since it's the mildest
		-- of the 3 (flat Chips, no Mult/xMult).
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].special = "silver"
			return true, "Silver Special, applied."
		end,
	},
	{
		id = "borrow_the_recipe", name = "Borrow the Recipe", icon = "📝", price = 5,
		cardCount = { min = 2, max = 2 },
		description = "Select 2 cards, copies the Garnish from the second onto the first (rank/suit/Special/Stamp untouched).",
		flavorText = "Grandma won't mind. Probably.",
		-- GAP-FILL: mirrors Neighborhood Watch's Stamp-only copy, but for
		-- Garnish -- previously the only way to copy a modifier between
		-- cards was Copy the Order (copies EVERYTHING: rank/suit/Garnish/
		-- Special/Stamp all at once). Now every modifier kind has its own
		-- targeted copy: Garnish (here), Stamp (Neighborhood Watch), or
		-- all of it (Copy the Order).
		apply = function(state, opts)
			local indices = (opts and opts.cardIndices) or {}
			if #indices ~= 2 then
				return false, "Select exactly 2 cards"
			end
			local target = state.hand[indices[1]]
			local source = state.hand[indices[2]]
			if not target or not source then
				return false, "Invalid selection"
			end
			target.garnish = source.garnish
			return true, "Garnish copied."
		end,
	},
	{
		id = "fresh_squeeze", name = "Fresh Squeeze", icon = "🍋", price = 4,
		cardCount = { min = 1, max = 1 },
		description = "Adds a random Stamp to 1 selected card.",
		flavorText = "Squeezed this morning, stamped this afternoon.",
		-- GAP-FILL: Sunday Special already does a random GARNISH (House)
		-- and Chef's Special already does a random SPECIAL (Secret) --
		-- this is the missing third leg, a random STAMP, completing the
		-- "random modifier of a given kind" family across all 3 kinds.
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			local rng = (opts and opts.rng) or math.random
			local stampIds = { "gold", "encore", "blue", "purple" }
			cards[1].stamp = randomChoice(stampIds, rng)
			return true, "Fresh Squeeze, applied."
		end,
	},

	-- ===== Phase 15 batch. Every Garnish/Special/Stamp id already has a =====
	-- ===== dedicated Recipe granting it (that space is fully saturated), =====
	-- ===== so this batch reaches for genuinely new operations instead. =====
	{
		id = "split_the_check", name = "Split the Check", icon = "🔀", price = 5,
		cardCount = { min = 2, max = 2 },
		description = "Select 2 cards, they swap rank and suit with each other (Garnish/Special/Stamp stay put).",
		flavorText = "You take mine and I'll take yours.",
		-- Distinct from Copy the Order (makes card 1 an identical copy of
		-- card 2) -- this exchanges the two, so both cards change and
		-- neither becomes a duplicate of the other.
		apply = function(state, opts)
			local indices = (opts and opts.cardIndices) or {}
			if #indices ~= 2 then
				return false, "Select exactly 2 cards"
			end
			local a = state.hand[indices[1]]
			local b = state.hand[indices[2]]
			if not a or not b then
				return false, "Invalid selection"
			end
			a.rank, b.rank = b.rank, a.rank
			a.suit, b.suit = b.suit, a.suit
			return true, "Checks split."
		end,
	},
	{
		id = "round_up", name = "Round Up", icon = "📈", price = 6,
		description = "Raises the rank of every card currently in your hand by 1 (caps at Ace).",
		flavorText = "Everyone at the table gets a little boost.",
		-- The whole-hand version of Upsell (which caps at 2 selected cards).
		apply = function(state)
			if #state.hand == 0 then
				return false, "Your hand is empty"
			end
			for _, card in ipairs(state.hand) do
				card.rank = math.min(14, card.rank + 1)
			end
			return true, "Rounded up!"
		end,
	},
	{
		id = "compd_discard", name = "Comp'd Discard", icon = "🎟️", price = 4,
		description = "+1 Discard, immediately, for the round in progress.",
		flavorText = "The keeper lets this one slide.",
		apply = function(state)
			state.discardsRemaining = (state.discardsRemaining or 0) + 1
			return true, "One more, on the house."
		end,
	},
}

-- ===== Menu Recipes (permanently level up a hand type) =====
-- One per Scoring.HandBase entry, generated so it can never drift out of
-- sync with the hand list.
do
	local flavorNames = {
		["High Card"]       = { name = "Snack Plate Recipe", icon = "🥨", flavorText = "Something small to nibble while you wait." },
		["Pair"]             = { name = "Two-for-One Recipe", icon = "🍢", flavorText = "Buy one, and the second one is on the house." },
		["Two Pair"]          = { name = "Double Trouble Recipe", icon = "🍡", flavorText = "Two skewers, two flavors, double the fun." },
		["Three of a Kind"]   = { name = "Triple Threat Recipe", icon = "🍕", flavorText = "Three slices, three toppings, one happy table." },
		["Straight"]          = { name = "Full Spread Recipe", icon = "🍱", flavorText = "Every dish lined up in a neat little row." },
		["Flush"]             = { name = "Matching Set Recipe", icon = "🍣", flavorText = "Every piece on the plate matches perfectly." },
		["Full House"]        = { name = "Full House Recipe", icon = "🍲", flavorText = "A pot big enough for the whole house." },
		["Four of a Kind"]    = { name = "Fourth Round Recipe", icon = "🍗", flavorText = "Four drumsticks, served piping hot." },
		["Straight Flush"]    = { name = "Grand Tasting Recipe", icon = "🎂", flavorText = "The fanciest cake the kitchen has ever baked." },
	}

	-- Build hands land rarely, so their Menu Recipe levels them twice (a committed build needs the supply to keep up).
	local MENU_LEVELS = {
		["High Card"] = 2,
		["Three of a Kind"] = 2, ["Straight"] = 2, ["Flush"] = 2, ["Full House"] = 2, ["Four of a Kind"] = 2,
	}
	-- A Straight Flush is also a Straight and a Flush, so its Recipe levels those two as well (one level each).
	local ALSO_LEVELS = { ["Straight Flush"] = { "Straight", "Flush" } }
	Recipes.MenuRecipes = {}
	for handName in pairs(Scoring.HandBase) do
		local levels = MENU_LEVELS[handName] or 1
		local flavor = flavorNames[handName] or { name = handName .. " Recipe", icon = "📖" }
		table.insert(Recipes.MenuRecipes, {
			id = "level_" .. handName:gsub("%s+", "_"):lower(),
			name = flavor.name,
			icon = flavor.icon,
			handName = handName,
			price = 3,
			handLevelAmount = levels,
			alsoLevels = ALSO_LEVELS[handName],
			description = ALSO_LEVELS[handName] and ("Levels up " .. handName .. ", Straight and Flush by 1.")
				or levels > 1 and ("Levels up " .. handName .. " by " .. levels .. " (+chips/+mult every time you play one).")
				or ("Levels up " .. handName .. " (+chips/+mult every time you play one)."),
			flavorText = flavor.flavorText or "A dependable dish from the tavern kitchen.",
			apply = function(state)
				state.handLevels[handName] = (state.handLevels[handName] or 0) + levels
				for _, other in ipairs(ALSO_LEVELS[handName] or {}) do
					state.handLevels[other] = (state.handLevels[other] or 0) + 1
				end
				return true, handName .. " leveled up!"
			end,
		})
	end
end

-- ===== Secret Recipes (rarer, higher risk/reward) =====

Recipes.SecretRecipes = {
	{
		id = "mystery_guest", name = "Mystery Guest", icon = "🎭", price = 6,
		description = "Destroys 1 random card in hand, adds 3 random Garnished face cards.",
		flavorText = "Nobody knows who they are, but they brought friends.",
		apply = function(state, opts)
			local rng = (opts and opts.rng) or math.random
			if #state.hand > 0 then
				table.remove(state.hand, rng(#state.hand))
			end
			local garnishIds = { "sweet", "zesty", "houseBlend", "iron", "golden", "lucky" }
			for _ = 1, 3 do
				local rank = ({ 11, 12, 13 })[rng(3)]
				local suit = randomChoice(Card.Suits, rng)
				local card = Card.new(rank, suit, { garnish = randomChoice(garnishIds, rng) })
				table.insert(state.hand, card)
			end
			return true, "A mystery guest arrives."
		end,
	},
	{
		id = "final_course", name = "Final Course", icon = "🍨", price = 6,
		description = "Destroys 1 random card in hand, adds 2 random Garnished Aces.",
		flavorText = "The last plate of the night is always the fanciest.",
		apply = function(state, opts)
			local rng = (opts and opts.rng) or math.random
			if #state.hand > 0 then
				table.remove(state.hand, rng(#state.hand))
			end
			local garnishIds = { "sweet", "zesty", "houseBlend", "iron", "golden", "lucky" }
			for _ = 1, 2 do
				local suit = randomChoice(Card.Suits, rng)
				local card = Card.new(14, suit, { garnish = randomChoice(garnishIds, rng) })
				table.insert(state.hand, card)
			end
			return true, "Last round, on the house."
		end,
	},
	{
		id = "loyalty_punch", name = "Loyalty Punch", icon = "🟨", price = 4,
		cardCount = { min = 1, max = 1 },
		description = "Adds a Gold Stamp (earn 3 Tips when it scores) to 1 selected card.",
		flavorText = "Nine punches done. This one is golden.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].stamp = "gold"
			return true, "Card punched."
		end,
	},
	{
		id = "chefs_special", name = "Chef's Special", icon = "👨‍🍳", price = 5,
		cardCount = { min = 1, max = 1 },
		description = "Adds a random Special (Silver/Gold/Rainbow) to 1 selected card.",
		flavorText = "Even the chef doesn't know what's in it.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			local rng = (opts and opts.rng) or math.random
			cards[1].special = randomChoice({ "silver", "gold", "rainbow" }, rng)
			return true, "Today's special, applied."
		end,
	},
	{
		id = "house_rules_order", name = "House Rules Order", icon = "🎲", price = 6,
		description = "Converts every card in your hand to a single random suit.",
		flavorText = "Tonight, everyone dresses the same.",
		apply = function(state, opts)
			local rng = (opts and opts.rng) or math.random
			local suit = randomChoice(Card.Suits, rng)
			for _, card in ipairs(state.hand) do
				card.suit = suit
			end
			return true, "Everyone matches now."
		end,
	},
	{
		id = "clean_sweep", name = "Clean Sweep", icon = "🧹", price = 8,
		description = "A random Patron gets a Rainbow Special; every other Patron leaves (normal refund).",
		flavorText = "Everyone out, except the guest of honor.",
		apply = function(state, opts)
			local rng = (opts and opts.rng) or math.random
			if #state.ownedPatrons == 0 then
				return false, "No Patrons to sweep"
			end
			local keepIndex = rng(#state.ownedPatrons)
			local kept = state.ownedPatrons[keepIndex]
			local refund = 0
			for i, patron in ipairs(state.ownedPatrons) do
				if i ~= keepIndex then
					refund = refund + math.floor(patron.price / 2)
				end
			end
			state.ownedPatrons = { kept }
			state.ownedPatronSpecials = state.ownedPatronSpecials or {}
			state.ownedPatronSpecials[kept.id] = "rainbow"
			state.tips = state.tips + refund
			return true, kept.name .. " gets the Rainbow treatment."
		end,
	},
	{
		id = "whole_menu_upgrade", name = "Whole Menu Upgrade", icon = "📈", price = 10,
		description = "Levels up EVERY poker hand type by 1.",
		flavorText = "New menus for every table at once.",
		apply = function(state)
			for handName in pairs(Scoring.HandBase) do
				state.handLevels[handName] = (state.handLevels[handName] or 0) + 1
			end
			return true, "The whole menu got better."
		end,
	},
	{
		id = "kitchen_secret", name = "Kitchen Secret", icon = "🟪", price = 5,
		cardCount = { min = 1, max = 1 },
		description = "Adds a Purple Stamp (creates a random House Recipe when this card is discarded) to 1 selected card.",
		flavorText = "Whisper it and it becomes a recipe.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].stamp = "purple"
			return true, "The kitchen shares a secret."
		end,
	},
	{
		id = "star_treatment", name = "Star Treatment", icon = "⭐", price = 6,
		description = "A random Patron at your table gets a Gold Special (+10 Mult), permanently.",
		short = "A random Patron gets a Gold Special (+10 Mult)",
		flavorText = "Red carpet, golden cushion, best seat in the house.",
		apply = function(state, opts)
			if #state.ownedPatrons == 0 then
				return false, "No Patrons to treat"
			end
			local rng = (opts and opts.rng) or math.random
			local choices = unreservedPatrons(state)
			if #choices == 0 then
				return false, "Every Patron already holds a Reserved seat"
			end
			local picked = randomChoice(choices, rng)
			state.ownedPatronSpecials = state.ownedPatronSpecials or {}
			state.ownedPatronSpecials[picked.id] = "gold"
			return true, picked.name .. " gets the Star Treatment."
		end,
	},
	{
		id = "patron_of_the_month", name = "Patron of the Month", icon = "🏅", price = 7,
		description = "A random Patron at your table gets a random Special (Silver/Gold/Rainbow), permanently.",
		flavorText = "Their portrait goes up on the wall.",
		apply = function(state, opts)
			if #state.ownedPatrons == 0 then
				return false, "No Patrons to honor"
			end
			local rng = (opts and opts.rng) or math.random
			local choices = unreservedPatrons(state)
			if #choices == 0 then
				return false, "Every Patron already holds a Reserved seat"
			end
			local picked = randomChoice(choices, rng)
			state.ownedPatronSpecials = state.ownedPatronSpecials or {}
			state.ownedPatronSpecials[picked.id] = randomChoice({ "silver", "gold", "rainbow" }, rng)
			return true, picked.name .. " is Patron of the Month."
		end,
	},
	{
		id = "fresh_start", name = "Fresh Start", icon = "🔄", price = 6,
		description = "Removes every Garnish, Special, and Stamp from every card currently in your hand.",
		short = "Clear every Garnish, Special and Stamp in hand",
		flavorText = "Clean slates for every card in your hand.",
		apply = function(state)
			for _, card in ipairs(state.hand) do
				card.garnish = nil
				card.special = nil
				card.stamp = nil
			end
			return true, "A clean slate."
		end,
	},
	{
		id = "fresh_delivery", name = "Fresh Delivery", icon = "🚚", price = 6,
		description = "Adds 1 random new card to your deck, with a random Garnish, Special, or Stamp already on it.",
		short = "Add 1 random dressed card to your deck",
		flavorText = "Straight off the cart and already decorated.",
		apply = function(state, opts)
			local rng = (opts and opts.rng) or math.random
			local rank = 1 + rng(13) -- rng(13) in [1,13] -> rank in [2,14]
			local suit = randomChoice(Card.Suits, rng)
			local idsByKind = {
				garnish = { "sweet", "zesty", "houseBlend", "brittle", "iron", "houseToken", "golden", "lucky" },
				special = { "silver", "gold", "rainbow" },
				stamp = { "gold", "encore", "blue", "purple" },
			}
			local kind = randomChoice({ "garnish", "special", "stamp" }, rng)
			local modifierId = randomChoice(idsByKind[kind], rng)
			local cardOpts = {}
			cardOpts[kind] = modifierId
			table.insert(state.discardPile, Card.new(rank, suit, cardOpts))
			return true, "A special delivery arrives."
		end,
	},
	{
		id = "sugar_shield", name = "Sugar Shield", icon = "🛡️", price = 6,
		description = "Brittle Garnish cards cannot shatter for the rest of this round.",
		flavorText = "A sugar glaze keeps the candy from cracking.",
		apply = function(state)
			state.brittleShieldRound = true
			return true, "Shielded for the rest of the round."
		end,
	},
	{
		id = "crowd_favorite", name = "Crowd Favorite", icon = "📣", price = 7,
		description = "Levels up whichever poker hand type you've played the most this run.",
		short = "Level up your most played hand",
		flavorText = "Play the hit song again!",
		apply = function(state)
			local bestHand, bestCount = nil, 0
			for handName, count in pairs(state.handStats) do
				-- Name breaks ties so the result never depends on pairs() order.
				if count > bestCount or (count == bestCount and handName < bestHand) then
					bestHand, bestCount = handName, count
				end
			end
			if not bestHand then
				return false, "You haven't played a hand yet this run"
			end
			state.handLevels[bestHand] = (state.handLevels[bestHand] or 0) + 1
			return true, bestHand .. " levels up!"
		end,
	},
	{
		id = "gold_standard", name = "Gold Standard", icon = "🏆", price = 6,
		cardCount = { min = 1, max = 1 },
		description = "Adds a Gold Special (+10 Mult) to 1 selected card.",
		flavorText = "Shiny, heavy and worth every coin.",
		-- See Silver Service (HouseRecipes) for why this + Rainbow Sprinkle
		-- exist -- rounding out the Special family with a deterministic way
		-- to get each tier, not just a random one via Chef's Special.
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].special = "gold"
			return true, "Gold Special, applied."
		end,
	},
	{
		id = "rainbow_sprinkle", name = "Rainbow Sprinkle", icon = "🌈", price = 8,
		cardCount = { min = 1, max = 1 },
		description = "Adds a Rainbow Special (x1.5 Mult) to 1 selected card.",
		flavorText = "Every color on top, and a little extra.",
		-- Priced highest of the 3 Special-granting Recipes -- Rainbow is an
		-- xMult (multiplicative), strictly the strongest of the 3 (Silver:
		-- flat Chips, Gold: flat Mult, Rainbow: xMult), matching how this
		-- codebase already prices xMult-granting Recipes/effects highest
		-- elsewhere (e.g. Clean Sweep, Patron of the Month).
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			cards[1].special = "rainbow"
			return true, "Rainbow Special, applied."
		end,
	},
	{
		id = "prime_reservation", name = "Prime Reservation", icon = "🎫", price = 7,
		description = "A random Patron at your table gets a Reserved Special (+1 Patron slot), permanently.",
		short = "A random Patron gets Reserved (+1 Patron slot)",
		flavorText = "The best table, held just for them.",
		-- GAP-FILL: RunState.patronSlotLimit already reads
		-- ownedPatronSpecials[patron.id] == "reserved" and grants +1 slot
		-- for it (see that function's own comment) -- but until now nothing
		-- in the entire codebase ever actually SET a Patron's Special to
		-- "reserved". Fully wired, genuinely dead code since the very
		-- first Special/Card.lua pass, exactly the kind of gap Star
		-- Treatment/Patron of the Month already fill for Gold/random.
		apply = function(state, opts)
			if #state.ownedPatrons == 0 then
				return false, "No Patrons to reserve for"
			end
			local rng = (opts and opts.rng) or math.random
			local picked = randomChoice(state.ownedPatrons, rng)
			state.ownedPatronSpecials = state.ownedPatronSpecials or {}
			state.ownedPatronSpecials[picked.id] = "reserved"
			return true, picked.name .. " gets a reserved seat."
		end,
	},

	-- ===== Phase 15 batch. =====
	{
		id = "everybodys_favorite", name = "Everybody's Favorite", icon = "🧁", price = 10,
		description = "Every Patron at your table gets a Silver Special (+50 Chips), permanently.",
		short = "Every Patron gets a Silver Special (+50 Chips)",
		flavorText = "Cupcakes for the whole table!",
		-- The "hit your whole table at once" counterpart to Star Treatment/
		-- Patron of the Month (both pick just 1 random Patron) -- priced
		-- highest of the Special-granting Recipes since it scales with
		-- table size instead of being capped at one Patron.
		apply = function(state)
			if #state.ownedPatrons == 0 then
				return false, "No Patrons to treat"
			end
			state.ownedPatronSpecials = state.ownedPatronSpecials or {}
			for _, patron in ipairs(state.ownedPatrons) do
				if state.ownedPatronSpecials[patron.id] ~= "reserved" then
					state.ownedPatronSpecials[patron.id] = "silver"
				end
			end
			return true, "Everyone gets the Silver treatment."
		end,
	},
	{
		id = "bedtime_bonus", name = "Bedtime Bonus", icon = "🌃", price = 8,
		description = "Doubles the Tips reward from the next round you win (stacks with a Boss Round's own double).",
		flavorText = "Sleep tight. Tomorrow's tips are twice as nice.",
		-- Sets a one-shot flag consumed by RunState.playHand's round-win
		-- reward block, then cleared -- same "flag set here, read and
		-- cleared once elsewhere" shape Sugar Shield's brittleShieldRound
		-- already established, so this reuses a proven pattern rather than
		-- inventing a new one.
		apply = function(state)
			state.bedtimeBonusActive = true
			return true, "Tonight pays double."
		end,
	},
}

-- ===== Biome House Recipes (WorldMap branch-end rewards, Engine/BiomeRewards.lua) =====
-- One per biome. Each puts an existing Garnish on exactly ONE selected card (the single-card versions of the
-- shop recipes), so there is no new mechanic and no road is stronger.
local function garnishRecipe(def, garnish, message)
	def.cardCount = { min = 1, max = 1 }
	def.rarity = "uncommon"
	def.apply = function(state, opts)
		local cards = cardsAt(state, opts and opts.cardIndices)
		if not cards or #cards ~= 1 then
			return false, "Select exactly 1 card"
		end
		cards[1].garnish = garnish
		return true, message
	end
	table.insert(Recipes.HouseRecipes, def)
end
garnishRecipe({ id = "honey_drizzle", name = "Honey Drizzle", icon = "🍯", price = 3, biome = "meadow",
	description = "Adds a Sweet Garnish (+30 Chips) to 1 selected card.",
	flavorText = "Gathered one flower at a time." }, "sweet", "Golden and sticky.")
garnishRecipe({ id = "riverside_chowder", name = "Riverside Chowder", icon = "🥣", price = 3, biome = "river",
	description = "Adds a Zesty Garnish (+4 Mult) to 1 selected card.",
	flavorText = "Best eaten on the bridge with the willows listening." }, "zesty", "Warm and peppery.")
garnishRecipe({ id = "summit_stew", name = "Summit Stew", icon = "🍲", price = 4, biome = "peaks",
	description = "Adds an Iron Garnish (x1.5 Mult while held) to 1 selected card.",
	flavorText = "Cooked at the top, where the air makes everything taste better." }, "iron", "Hearty and heavy.")
garnishRecipe({ id = "date_cake", name = "Date Cake", icon = "🍰", price = 4, biome = "desert",
	description = "Adds a Golden Garnish (earn 3 Tips if held at round end) to 1 selected card.",
	short = "Golden Garnish (3 Tips if held) on 1 card",
	flavorText = "A treat from the oasis, wrapped in a palm leaf." }, "golden", "Sweet as the oasis.")
garnishRecipe({ id = "bog_stew", name = "Bog Stew", icon = "🍵", price = 4, biome = "swamp",
	description = "Adds House Blend (counts as every suit) to 1 selected card.",
	flavorText = "Looks odd, tastes of every garden at once." }, "houseBlend", "A little of everything.")
garnishRecipe({ id = "frost_pudding", name = "Frost Pudding", icon = "🍮", price = 3, biome = "snow",
	description = "Adds a Sweet Garnish (+30 Chips) to 1 selected card.",
	flavorText = "Chilled on a windowsill under the lanterns." }, "sweet", "Cool and creamy.")
garnishRecipe({ id = "sea_biscuit", name = "Sea Biscuit", icon = "🥨", price = 3, biome = "coast",
	description = "Adds a Zesty Garnish (+4 Mult) to 1 selected card.",
	flavorText = "Salty, crunchy and loved by every lighthouse cat." }, "zesty", "Salty and bright.")

-- ===== Second batch: 16 Recipes for build variety =====
-- 6 hand level-ups (Secret: the multi-hand ones are stronger than a plain Menu Recipe, and Menu Recipes are never
-- gated), 5 card modifiers and 5 strategic ones (House). Every id has a `recipe_subjects` prompt in
-- tools/patron_art/prompts.json and an unlock rule in Engine/Unlocks.lua; descriptions are 14 words or fewer.
do
	local function levelRecipe(def, hands, amount)
		def.hands, def.amount = hands, amount
		def.apply = function(state)
			for _, handName in ipairs(hands) do
				state.handLevels[handName] = (state.handLevels[handName] or 0) + amount
			end
			return true, table.concat(hands, " and ") .. " level up!"
		end
		table.insert(Recipes.SecretRecipes, def)
	end
	levelRecipe({ id = "pair_platter", name = "Pair Platter", icon = "🍽️", price = 5,
		description = "Levels up Pair and Two Pair by 2.", flavorText = "Two plates side by side." }, { "Pair", "Two Pair" }, 2)
	levelRecipe({ id = "suit_platter", name = "Suit Platter", icon = "🥗", price = 5,
		description = "Levels up Flush and Straight Flush by 2.", flavorText = "Everything on the plate matches." }, { "Flush", "Straight Flush" }, 2)
	levelRecipe({ id = "row_platter", name = "Row Platter", icon = "🍱", price = 5,
		description = "Levels up Straight and Three of a Kind by 2.", flavorText = "Neat rows and hearty thirds." }, { "Straight", "Three of a Kind" }, 2)
	levelRecipe({ id = "feast_platter", name = "Feast Platter", icon = "🍖", price = 5,
		description = "Levels up Full House and Four of a Kind by 2.", flavorText = "The big table finally gets its feast." }, { "Full House", "Four of a Kind" }, 2)
	levelRecipe({ id = "single_serving", name = "Single Serving", icon = "🥣", price = 4,
		description = "Levels up High Card by 5.", flavorText = "One small bowl, made very well." }, { "High Card" }, 5)
	table.insert(Recipes.SecretRecipes, {
		id = "fresh_menu", name = "Fresh Menu", icon = "🌱", price = 4,
		description = "Levels up the hand you have played the fewest times.",
		flavorText = "Time to give the quiet dishes some love.",
		apply = function(state)
			local worst, worstCount
			for handName, count in pairs(state.handStats) do
				if count > 0 and (not worst or count < worstCount or (count == worstCount and handName < worst)) then
					worst, worstCount = handName, count
				end
			end
			if not worst then
				return false, "You haven't played a hand yet this run"
			end
			state.handLevels[worst] = (state.handLevels[worst] or 0) + 1
			return true, worst .. " levels up!"
		end,
	})

	local SPECIAL_IDS = { "silver", "gold", "rainbow" }
	local STAMP_IDS = { "gold", "encore", "blue", "purple" }
	local GARNISH_IDS = { "sweet", "zesty", "houseBlend", "brittle", "iron", "houseToken", "golden", "lucky" }
	-- puts a modifier on 1..maxCards selected cards; `pick(rng)` returns the id for each card
	local function modifierRecipe(def, maxCards, field, pick, message)
		def.cardCount = { min = 1, max = maxCards }
		def.apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards < 1 or #cards > maxCards then
				return false, maxCards == 1 and "Select exactly 1 card" or ("Select 1-" .. maxCards .. " cards")
			end
			local rng = (opts and opts.rng) or math.random
			for _, card in ipairs(cards) do
				card[field] = pick(rng)
			end
			return true, message
		end
		table.insert(Recipes.HouseRecipes, def)
	end
	modifierRecipe({ id = "cooks_choice", name = "Cook's Choice", icon = "🥘", price = 5,
		description = "Adds a random Special to up to 2 selected cards.", flavorText = "The cook picks the finest for you." },
		2, "special", function(rng) return randomChoice(SPECIAL_IDS, rng) end, "Chef's pick, applied.")
	modifierRecipe({ id = "stamp_collector", name = "Stamp Collector", icon = "📮", price = 5,
		description = "Adds a random Stamp to up to 2 selected cards.", flavorText = "Every card deserves a little postmark." },
		2, "stamp", function(rng) return randomChoice(STAMP_IDS, rng) end, "Stamped and sent.")
	modifierRecipe({ id = "family_style", name = "Family Style", icon = "🍛", price = 4,
		description = "Adds a random Garnish to up to 3 selected cards.", flavorText = "One big bowl, passed around the table." },
		3, "garnish", function(rng) return randomChoice(GARNISH_IDS, rng) end, "Served family style.")
	modifierRecipe({ id = "silver_platter", name = "Silver Platter", icon = "🍴", price = 7,
		description = "Adds a Silver Special (+50 Chips) to up to 2 selected cards.", flavorText = "Served on the good tray." },
		2, "special", function() return "silver" end, "Polished and shining.")
	modifierRecipe({ id = "gold_leaf", name = "Gold Leaf", icon = "🏵️", price = 6,
		description = "Adds a Gold Stamp (3 Tips when it scores) to up to 2 cards.", flavorText = "A thin sheet of shine on top." },
		2, "stamp", function() return "gold" end, "Gilded and grand.")

	-- strategic recipes
	table.insert(Recipes.HouseRecipes, {
		id = "patron_echo", name = "Patron Echo", icon = "🪞", price = 9,
		description = "A random Patron at your table gets a copy of itself.",
		flavorText = "Same smile, same stool, and one more of them.",
		apply = function(state, opts, deps)
			if #state.ownedPatrons == 0 then
				return false, "You have no Patron to echo"
			end
			if deps and deps.patronSlotLimit and #state.ownedPatrons >= deps.patronSlotLimit then
				return false, "Your table is full, sell a Patron to make room"
			end
			local rng = (opts and opts.rng) or math.random
			local original = randomChoice(state.ownedPatrons, rng)
			local copy = {}
			for key, value in pairs(original) do
				copy[key] = value
			end
			table.insert(state.ownedPatrons, copy)
			return true, original.name .. " has an echo."
		end,
	})
	table.insert(Recipes.HouseRecipes, {
		id = "twin_card", name = "Twin Card", icon = "👯", price = 5,
		cardCount = { min = 1, max = 1 },
		description = "Adds an exact copy of 1 selected card to your deck.",
		flavorText = "Two of the very same, down to the stain.",
		apply = function(state, opts)
			local cards = cardsAt(state, opts and opts.cardIndices)
			if not cards or #cards ~= 1 then
				return false, "Select exactly 1 card"
			end
			local c = cards[1]
			table.insert(state.discardPile, Card.new(c.rank, c.suit, { garnish = c.garnish, special = c.special, stamp = c.stamp }))
			return true, "A twin joins the deck."
		end,
	})
	table.insert(Recipes.HouseRecipes, {
		id = "swap_out", name = "Swap Out", icon = "🔃", price = 4,
		cardCount = { min = 1, max = 1 },
		description = "Destroys 1 selected card and replaces it with a random plain card.",
		short = "Replace 1 selected card with a random plain card",
		flavorText = "Out with the old, in with something fresh.",
		apply = function(state, opts)
			local indices = (opts and opts.cardIndices) or {}
			if #indices ~= 1 or not state.hand[indices[1]] then
				return false, "Select exactly 1 card"
			end
			local rng = (opts and opts.rng) or math.random
			state.hand[indices[1]] = Card.new(1 + rng(13), randomChoice(Card.Suits, rng))
			return true, "Swapped out."
		end,
	})
	table.insert(Recipes.HouseRecipes, {
		id = "suit_flip", name = "Suit Flip", icon = "🪁", price = 5,
		description = "Hearts and Spades trade places in your hand, and so do Diamonds and Clubs.",
		short = "Hearts and Spades swap, Diamonds and Clubs swap",
		flavorText = "Turn the whole table inside out.",
		apply = function(state)
			local flip = { Hearts = "Spades", Spades = "Hearts", Diamonds = "Clubs", Clubs = "Diamonds" }
			local changed = 0
			for _, card in ipairs(state.hand) do
				local to = flip[card.suit]
				if to then
					card.suit = to
					changed = changed + 1
				end
			end
			if changed == 0 then
				return false, "No cards in your hand"
			end
			return true, "Suits flipped."
		end,
	})
	table.insert(Recipes.HouseRecipes, {
		id = "patron_shuffle", name = "Patron Shuffle", icon = "🎰", price = 6,
		description = "Pay 4 Tips: a random Patron swaps for a new one.",
		flavorText = "A fresh face walks in as the old one leaves.",
		apply = function(state, opts, deps)
			local Patrons = deps and deps.Patrons
			if not Patrons or #state.ownedPatrons == 0 then
				return false, "You have no Patron to swap"
			end
			if state.tips < 4 then
				return false, "Needs 4 Tips"
			end
			local owned = {}
			for _, p in ipairs(state.ownedPatrons) do
				owned[p.id] = true
			end
			local available = {}
			for _, p in ipairs(Patrons.Definitions) do
				if not owned[p.id] then
					table.insert(available, p)
				end
			end
			if #available == 0 then
				return false, "Every Patron is already at your table"
			end
			local rng = (opts and opts.rng) or math.random
			-- a Patron holding a Reserved Special carries a seat, so it never leaves in a swap (the new one would not hold it)
			local swappable = {}
			for i, p in ipairs(state.ownedPatrons) do
				if (state.ownedPatronSpecials or {})[p.id] ~= "reserved" then
					swappable[#swappable + 1] = i
				end
			end
			if #swappable == 0 then
				return false, "Every Patron holds a Reserved seat"
			end
			local index = swappable[rng(#swappable)]
			local old = state.ownedPatrons[index]
			local new = randomChoice(available, rng)
			state.ownedPatrons[index] = new
			state.tips = state.tips - 4
			return true, old.name .. " leaves, " .. new.name .. " sits down."
		end,
	})
end

-- BOSS COUNTERPLAY: which boss rule tags a Recipe truly helps against (Engine/BossCounters.lua). EDIT ME.
local RECIPE_COUNTERS = {
	compd_discard = { "fewerDiscards", "slowStart", "lowHandSize" }, downsize = { "oddRank" }, fresh_delivery = { "cardToss", "lowHandSize" },
	fresh_menu = { "noRepeat" }, gold_standard = { "targetBoost" }, house_blend_order = { "suitDebuff" },
	suit_flip = { "suitDebuff" }, suit_swap = { "suitDebuff" }, tabs_on_the_house = { "tipsDrain" },
	tip_doubler = { "tipsDrain" }, twin_card = { "cardToss" }, upsell = { "faceDebuff", "oddRank" },
	well_stocked = { "lowHandSize", "cardToss" }, whole_menu_upgrade = { "targetBoost", "noRepeat" }, wildcard_swap = { "oddRank", "noRepeat" },
}
for _, catalog in ipairs({ Recipes.HouseRecipes, Recipes.MenuRecipes, Recipes.SecretRecipes }) do
	for _, recipe in ipairs(catalog) do
		recipe.counters = RECIPE_COUNTERS[recipe.id]
	end
end

function Recipes.getHouseRecipeById(id)
	for _, r in ipairs(Recipes.HouseRecipes) do
		if r.id == id then return r end
	end
	return nil
end

function Recipes.getMenuRecipeById(id)
	for _, r in ipairs(Recipes.MenuRecipes) do
		if r.id == id then return r end
	end
	return nil
end

function Recipes.getSecretRecipeById(id)
	for _, r in ipairs(Recipes.SecretRecipes) do
		if r.id == id then return r end
	end
	return nil
end

function Recipes.randomHouseRecipeId(rng)
	return randomChoice(Recipes.HouseRecipes, rng).id
end

function Recipes.randomMenuRecipeForHand(handName)
	for _, r in ipairs(Recipes.MenuRecipes) do
		if r.handName == handName then return r end
	end
	return nil
end

return Recipes
