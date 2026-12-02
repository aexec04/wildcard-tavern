--[[
	Scoring.lua
	Turns an evaluated hand into a final score.

	Formula (same shape as the reference genre convention, our own numbers):
		Chips  = HandBase.chips + HandLevelGrowth.chips*level + per-card chips
		Mult   = HandBase.mult  + HandLevelGrowth.mult*level  + per-card mult
		            + Patron flat-mult bonuses
		XMult  = product of every x-multiplier source (card Specials/Garnishes,
		            Patron multMultiplier bonuses, Iron Garnish held-in-hand bonus)
		Score  = Chips * (Mult * XMult)

	The returned `mult` value already has XMult folded in (mult = Mult * XMult)
	-- callers that just want "the number to multiply chips by" use it as-is;
	callers that want the breakdown get it in the 4th return value.

	This "chips x mult" shape is a common pattern across many card-battler
	roguelikes -- the specific numbers below are our own original balance
	pass, not copied from any other game.
]]

local SetBonuses = require(script.Parent.SetBonuses) -- Patron set bonuses: three Patrons that make a team
local Bonds = require(script.Parent.Bonds) -- Patron Bonds: a small extra when two bonded Patrons both trigger
local Card = require(script.Parent.Card)

local Scoring = {}

-- Base chips/mult per hand name. Original numbers.
Scoring.HandBase = {
	["High Card"]       = { chips = 5,   mult = 1 },
	["Pair"]             = { chips = 10,  mult = 2 },
	["Two Pair"]          = { chips = 20,  mult = 2 },
	["Three of a Kind"]   = { chips = 30, mult = 3 },
	["Straight"]          = { chips = 30, mult = 4 },
	["Flush"]             = { chips = 40, mult = 5 },
	["Full House"]        = { chips = 40, mult = 4 },
	["Four of a Kind"]    = { chips = 60, mult = 7 },
	["Straight Flush"]    = { chips = 100, mult = 8 },
}

-- Menu Recipes (see Recipes.lua) permanently raise a hand type's Level,
-- which raises its base chips/mult by this much per Level. Original
-- numbers, tuned so leveling up a hand you use often is a real strategy,
-- not just a shop side-grade.
Scoring.HandLevelGrowth = {
	["High Card"]       = { chips = 10, mult = 1 },
	["Pair"]             = { chips = 15, mult = 1 },
	["Two Pair"]          = { chips = 20, mult = 1 },
	["Three of a Kind"]   = { chips = 50, mult = 9 },
	["Straight"]          = { chips = 50, mult = 8 },
	["Flush"]             = { chips = 45, mult = 7 },
	["Full House"]        = { chips = 50, mult = 8 },
	["Four of a Kind"]    = { chips = 55, mult = 8 },
	["Straight Flush"]    = { chips = 70, mult = 10 },
}

-- `rng` follows the same convention as Deck.shuffle/BossRounds.pick:
-- rng(n) returns an integer in [1, n]. A "1 in N" chance hits when that
-- roll comes up 1, so tests can force a hit with `function() return 1 end`
-- or force a miss with the default identity-style rng (as long as N > 1).
-- A "never lucky" rng: a 1 in N roll hits on 1, so answering N misses every roll (for any N above 1). The client's
-- hand preview scores with this, so a preview shows the part of the score that is certain and never a lucky roll the
-- server did not make. The real hand is rolled once, on the server, and reported back (RunState state.lastPlay).
function Scoring.noLuck(n)
	return n
end

local function chanceHits(rng, oneInN)
	if not oneInN or oneInN < 1 then
		return false
	end
	return rng(oneInN) == 1
end

--[[
	handResult: result of HandEvaluator.evaluate(cards)
	ownedPatrons: array of Patron instances (see Patrons.lua), may be empty
	context: table with extra info patrons/effects might care about:
		{
			allPlayedCards, handsRemaining, discardsRemaining, isLastHand,
			night, round,
			heldCards,   -- cards left in hand (NOT played) at scoring time --
			             -- drives Iron Garnish's "while held" bonus
			handLevels,  -- { [handName] = level }, from RunState -- drives
			             -- Menu Recipe hand-leveling bonuses
			debuff,      -- nil | "FaceCards" | "Hearts" | "Diamonds" | "Clubs" | "Spades"
			             -- from a Boss Round modifier -- matching scoring
			             -- cards contribute nothing this hand
			rng,         -- optional, defaults to math.random; rng(n) -> [1,n]
		}

	Returns: score, chips, mult, extra
		extra = { tipsEarned = number, brokenCards = {card, ...}, breakdown = {...} }
		  tipsEarned   -- Tips to award immediately (Gold Stamp / Lucky Garnish
		                  procs / patron `tips` bonuses) -- caller adds this
		                  to state.tips
		  brokenCards  -- Brittle Garnish cards that shattered this hand --
		                  caller should remove these from the deck for good
		  breakdown    -- ordered list of every individual scoring event that
		                  contributed to this hand's final Chips/Mult/XMult,
		                  in the exact order they're applied below (base hand
		                  value, then each scoring card's rank/Garnish/Special/
		                  Stamp, then held-card Iron Garnish, then each owned
		                  Patron's effect + Special). Each entry is
		                  { kind = "chips"|"mult"|"xmult"|"tips", amount = number,
		                  label = string, source = {...} }. This is ADDITIVE
		                  data purely for client-side scoring "juice"
		                  (Client/ScorePopup.lua plays it back as a sequenced,
		                  per-card reveal) -- nothing in the engine reads its
		                  own breakdown back, so it can never desync the
		                  actual chips/mult/score math above.

		                  `source` lets the client trace an entry back to
		                  whatever physically caused it, so it can animate
		                  the right on-screen thing instead of just a
		                  generic HUD number:
		                    { type = "hand" }                    -- base hand value, no specific card
		                    { type = "card", card = <Card> }     -- a played card's own rank/Garnish/Special/Stamp
		                    { type = "heldCard", card = <Card> } -- Iron Garnish while held (not played)
		                    { type = "patron", patronId = string, patron = <Patron> }
		                  `card`/`patron` are the SAME table references
		                  passed into this call (handResult.scoringCards /
		                  context.heldCards / ownedPatrons all flow straight
		                  through from whatever the caller passed in -- see
		                  RunState.playHand and init.client.lua's
		                  computeHandPreview, which both build these from
		                  the literal cards in state.hand) -- so a caller
		                  can match a breakdown entry back to a specific
		                  on-screen card/Patron with plain `==` reference
		                  equality, no id-plumbing needed. `kind = "tips"`
		                  entries (Gold Stamp, Lucky Garnish procs, a
		                  Patron's flat tips bonus) are new this pass too --
		                  previously tips were added to `tipsEarned` with no
		                  breakdown entry at all, so a Lucky Garnish payout
		                  was invisible to the client-side reveal.
]]
function Scoring.calculate(handResult, ownedPatrons, context)
	ownedPatrons = ownedPatrons or {}
	context = context or {}
	local rng = context.rng or math.random

	local base = Scoring.HandBase[handResult.name]
	assert(base, "Unknown hand name: " .. tostring(handResult.name))

	local level = (context.handLevels and context.handLevels[handResult.name]) or 0
	local growth = Scoring.HandLevelGrowth[handResult.name] or { chips = 0, mult = 0 }

	local chips = base.chips + growth.chips * level
	local mult = base.mult + growth.mult * level -- flat mult; xmult folded in at the end
	local xmult = 1
	local tipsEarned = 0
	local brokenCards = {}

	-- See the big comment above Scoring.calculate -- this only ever gets
	-- APPENDED to, never read back into the actual chips/mult/xmult math.
	local breakdown = {}
	local handSource = { type = "hand" }
	table.insert(breakdown, { kind = "chips", amount = chips, label = handResult.name, source = handSource })
	table.insert(breakdown, { kind = "mult", amount = mult, label = handResult.name, source = handSource })

	local debuff = context.debuff
	-- Frozen Hand: the first card you play each hand scores nothing (the first of context.allPlayedCards, which keeps hand order)
	local frozenCard = context.firstCardOut and context.allPlayedCards and context.allPlayedCards[1] or nil
	local twistDebuff = context.twistDebuff -- Endless night twist (Single Suit Night), on top of any Boss Round debuff
	local function isDebuffed(card)
		return card == frozenCard or Card.isOut(card, debuff) or Card.isOut(card, twistDebuff)
	end

	-- Scores ONE trigger of a single card's own rank + Garnish + Special +
	-- Stamp. Called twice for a card with an Encore Stamp.
	local function scoreCardOnce(card)
		local dChips, dMult, dXMult, dTips = Card.chipValue(card), 0, 1, 0

		local g = card.garnish and Card.Garnishes[card.garnish]
		if g then
			dChips = dChips + (g.chips or 0)
			dMult = dMult + (g.mult or 0)
			if g.xmult then
				dXMult = dXMult * g.xmult
			end
			if g.luckyMultOneInN and chanceHits(rng, g.luckyMultOneInN) then
				dMult = dMult + g.luckyMult
			end
			if g.luckyTipsOneInN and chanceHits(rng, g.luckyTipsOneInN) then
				dTips = dTips + g.luckyTips
			end
		end

		local s = card.special and Card.Specials[card.special]
		if s then
			dChips = dChips + (s.chips or 0)
			dMult = dMult + (s.mult or 0)
			if s.xmult then
				dXMult = dXMult * s.xmult
			end
		end

		local mk = card.mark and Card.Marks[card.mark]
		if mk then
			dChips = dChips + (mk.chips or 0)
			dMult = dMult + (mk.mult or 0)
			if mk.xmult then
				dXMult = dXMult * mk.xmult
			end
		end

		local st = card.stamp and Card.Stamps[card.stamp]
		if st and st.scoreTips then
			dTips = dTips + st.scoreTips
		end

		return dChips, dMult, dXMult, dTips
	end

	for _, card in ipairs(handResult.scoringCards) do
		if not isDebuffed(card) then
			local triggers = 1
			local stamp = card.stamp and Card.Stamps[card.stamp]
			if stamp and stamp.retrigger then
				triggers = 2
			end

			local cardSource = { type = "card", card = card }
			for _ = 1, triggers do
				local dChips, dMult, dXMult, dTips = scoreCardOnce(card)
				chips = chips + dChips
				mult = mult + dMult
				xmult = xmult * dXMult
				tipsEarned = tipsEarned + dTips

				local cardLabel = Card.toString(card)
				if dChips ~= 0 then
					table.insert(breakdown, { kind = "chips", amount = dChips, label = cardLabel, source = cardSource })
				end
				if dMult ~= 0 then
					table.insert(breakdown, { kind = "mult", amount = dMult, label = cardLabel, source = cardSource })
				end
				if dXMult ~= 1 then
					table.insert(breakdown, { kind = "xmult", amount = dXMult, label = cardLabel, source = cardSource })
				end
				-- NEW: Gold Stamp / Lucky Garnish tips procs previously had
				-- no breakdown entry at all (only tipsEarned was bumped) --
				-- so the client-side reveal could never show a money flash
				-- for them. Purely additive, same as every other kind here.
				if dTips ~= 0 then
					table.insert(breakdown, { kind = "tips", amount = dTips, label = cardLabel, source = cardSource })
				end
			end

			-- "Sugar Shield" Secret Recipe protects Brittle Garnish cards
			-- from shattering for the rest of the round it was used in.
			local garnish = card.garnish and Card.Garnishes[card.garnish]
			if garnish and garnish.breakOneInN and not context.brittleShielded and chanceHits(rng, garnish.breakOneInN) then
				table.insert(brokenCards, card)
			end
		end
	end

	-- Iron Garnish: x1.5 Mult for each copy held in hand (NOT played).
	for _, card in ipairs(context.heldCards or {}) do
		local g = card.garnish and Card.Garnishes[card.garnish]
		if g and g.heldXMult then
			xmult = xmult * g.heldXMult
			table.insert(breakdown, { kind = "xmult", amount = g.heldXMult, label = Card.toString(card) .. " (held)", source = { type = "heldCard", card = card } })
		end
	end

	-- ownedPatrons/patronIndex let a patron's effect look at (or copy) its
	-- neighbors' abilities (see "The Understudy" / "Second Opinion").
	local ownedPatronSpecials = context.ownedPatronSpecials or {}
	context.ownedPatrons = ownedPatrons
	local patronBonuses = {} -- [i] = that Patron's effect result this hand (Patron Bonds read it after the loop)
	for i, patron in ipairs(ownedPatrons) do
		context.patronIndex = i
		local patronSource = { type = "patron", patronId = patron.id, patron = patron }
		local bonus = patron.effect(handResult, context) or {}
		patronBonuses[i] = bonus
		local chipsFactor = context.patronChipsFactor -- Quiet Tavern: a Patron's Chips bonus is cut (rounded down)
		if chipsFactor and chipsFactor ~= 1 and bonus.chips then
			bonus = { chips = math.floor(bonus.chips * chipsFactor), mult = bonus.mult, multMultiplier = bonus.multMultiplier, tips = bonus.tips }
		end
		local power = context.patronPower -- Challenge "One Seat": every Patron effect counts double
		if power and power ~= 1 then
			bonus = {
				chips = bonus.chips and bonus.chips * power or nil, mult = bonus.mult and bonus.mult * power or nil,
				multMultiplier = bonus.multMultiplier and ((bonus.multMultiplier - 1) * power + 1) or nil,
				-- Tips stay whole (Loud Crowd's 1.25x would leave 2.5 Tips, which breaks every %d text and the banked total)
				tips = bonus.tips and (bonus.tips >= 0 and math.floor(bonus.tips * power) or math.ceil(bonus.tips * power)) or nil,
			}
		end
		chips = chips + (bonus.chips or 0)
		mult = mult + (bonus.mult or 0)
		if bonus.chips and bonus.chips ~= 0 then
			table.insert(breakdown, { kind = "chips", amount = bonus.chips, label = patron.name, source = patronSource })
		end
		if bonus.mult and bonus.mult ~= 0 then
			table.insert(breakdown, { kind = "mult", amount = bonus.mult, label = patron.name, source = patronSource })
		end
		if bonus.multMultiplier then
			xmult = xmult * bonus.multMultiplier
			table.insert(breakdown, { kind = "xmult", amount = bonus.multMultiplier, label = patron.name, source = patronSource })
		end
		-- NEW: a Patron's flat tips bonus previously had no breakdown entry
		-- either (see the matching Gold Stamp/Lucky Garnish note above).
		if bonus.tips and bonus.tips ~= 0 then
			table.insert(breakdown, { kind = "tips", amount = bonus.tips, label = patron.name, source = patronSource })
		end
		tipsEarned = tipsEarned + (bonus.tips or 0)

		-- A Special applied to this Patron (Silver/Gold/Rainbow -- e.g. via
		-- the "Clean Sweep" or "Star Treatment" Secret Recipes) contributes
		-- its Chips/Mult/XMult every hand, same numbers as on a card. The
		-- Reserved Special has no chips/mult/xmult fields, so it's a no-op
		-- here -- its +1 Patron slot effect is handled separately in
		-- RunState.patronSlotLimit.
		local specialId = ownedPatronSpecials[patron.id]
		local special = specialId and Card.Specials[specialId]
		if special then
			chips = chips + (special.chips or 0)
			mult = mult + (special.mult or 0)
			if special.chips and special.chips ~= 0 then
				table.insert(breakdown, { kind = "chips", amount = special.chips, label = patron.name .. "'s Special", source = patronSource })
			end
			if special.mult and special.mult ~= 0 then
				table.insert(breakdown, { kind = "mult", amount = special.mult, label = patron.name .. "'s Special", source = patronSource })
			end
			if special.xmult then
				xmult = xmult * special.xmult
				table.insert(breakdown, { kind = "xmult", amount = special.xmult, label = patron.name .. "'s Special", source = patronSource })
			end
		end
	end

	-- PATRON BONDS (Engine/Bonds.lua): when both ends of a bond triggered, each Patron earns one small extra, once per hand.
	if not context.bondsOff then
		local extras = Bonds.extras(Bonds.find(ownedPatrons), patronBonuses)
		local order = {}
		for i in pairs(extras) do
			order[#order + 1] = i
		end
		table.sort(order)
		for _, i in ipairs(order) do
			local extra = extras[i]
			local patron = ownedPatrons[i]
			local source = { type = "patron", patronId = patron.id, patron = patron, bond = extra.bond.name }
			if extra.kind == "mult" then
				mult = mult + extra.amount
			elseif extra.kind == "multMultiplier" then
				xmult = xmult * (1 + extra.amount)
			elseif extra.kind == "chips" then
				chips = chips + extra.amount
			else
				tipsEarned = tipsEarned + extra.amount
			end
			local isX = extra.kind == "multMultiplier"
			table.insert(breakdown, { kind = isX and "xmult" or extra.kind, amount = isX and (1 + extra.amount) or extra.amount,
				label = extra.bond.name, source = source })
		end
	end

	-- PATRON SET BONUSES (Engine/SetBonuses.lua): once per hand each formed set adds its reward.
	if not context.bondsOff then
		for _, set in ipairs(SetBonuses.find(ownedPatrons, patronBonuses)) do
			local patron = ownedPatrons[set.members[1]]
			local source = { type = "patron", patronId = patron.id, patron = patron, set = set.name }
			if set.kind == "mult" then
				mult = mult + set.amount
			elseif set.kind == "xmult" then
				xmult = xmult * set.amount
			else
				tipsEarned = tipsEarned + set.amount
			end
			table.insert(breakdown, { kind = set.kind, amount = set.amount, label = set.name, source = source })
		end
	end

	mult = mult * xmult
	local score = chips * mult
	return score, chips, mult, { tipsEarned = tipsEarned, brokenCards = brokenCards, breakdown = breakdown }
end

return Scoring
