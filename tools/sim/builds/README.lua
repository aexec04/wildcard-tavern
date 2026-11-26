--[[
	Build profile contract (bot "build"). One file per strategy: tools/sim/builds/<id>.lua returns a table.
	Run:  texlua tools/run_sim.lua --bot build --build <id> --runs 200
	      texlua tools/run_sim.lua --build all --runs 200          (one summary line + clear rate per Night, per profile)
	      texlua tools/run_sim.lua --build-table --runs 200 [--out-outbox]   (table of clear rate Night 1 to 10 and win rate)
	Every field is optional; a missing field falls back to the decent builder bot. Do not edit Sim.lua or run_sim.lua.
	Files starting with an underscore are test stubs (_baseline is the no-preference control); README.lua is ignored.

	return {
		id = "flush",                 -- same as the file name
		label = "Flush build",        -- shown in tables
		hands = {                     -- weights, names exactly as HandEvaluator.HandOrder:
			["Flush"] = 1.0,          -- High Card, Pair, Two Pair, Three of a Kind, Straight, Flush, Full House,
			["Straight Flush"] = 1.0, -- Four of a Kind, Straight Flush. Missing or 0 = not preferred.
		},                            -- Among preferred hands the bot ranks plays by score x weight.
		playBias = 0.15,              -- a preferred hand is played while it scores within this fraction of the best play
		                              -- (default 0.15). Draws into preferred hands also count (1 + playBias) x in discard rollouts.
		recipeHand = "Flush",         -- Menu Recipes for this hand are used first and ranked top in packs; other hands'
		                              -- Menu Recipes are only used to free a full recipe box
		patronBonus = function(def, owned)
			-- def: Patron definition (Engine/Patrons, has .id, .price, ...); owned: array of owned Patron definitions.
			-- Return a fraction. Patron value = probe gain x (1 + bonus), plus 0.05 x bonus when bonus > 0 (so a Patron the
			-- neutral probe cannot see can still be bought). -1 or less makes a Patron worthless. Applies to shop buys,
			-- pack picks and the choice of which owned Patron to sell (SWAP_FACTOR as today).
			if def.id == "some_flush_patron" then return 0.5 end
			return 0
		end,
		keepRule = function(hand)
			-- hand: array of card tables (rank 2..14, suit). Return the cards to KEEP when discarding: an array of cards taken
			-- from `hand`, or an array of positions, or a set { [card] = true }. The bot tosses the rest (5 at most) and
			-- compares this draw with its default draws by sampled redraws, so a bad rule costs little.
			local keep = {}
			-- ...
			return keep
		end,
		reroll = true,                -- false: never reroll the shop; default true (reroll while Tips allow, up to
		                              -- MAX_REROLLS_PER_VISIT, when the offers did not fit)
	}
]]

return nil
