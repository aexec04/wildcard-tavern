# Full House build notes

Profile: tools/sim/builds/full_house.lua. Run: `texlua tools/run_sim.lua --bot build --build full_house --runs 100 --jobs 4`
(standard deck, standard difficulty, stake 1; 100 run samples, so plus or minus 5 points of win rate).

## What it does
- Hand weights: Full House 1.5, Three of a Kind 0.9, Four of a Kind 0.6, Pair 0.2. playBias 0.3. recipeHand Full House.
- keepRule: quad stays; triple plus a pair stays whole; a lone triple is kept and the rest tossed to draw a pair;
  with no triple it keeps every pair (two pairs sit one card from a Full House), else the two highest cards.
- Patrons that pay on a Full House: house_special, kitchen_duo, triple_scoop, threes_company, regulars_round, big_portions,
  lucky_dice, pair_parade, steady_hand (exactly 5 cards), fair_share, lucky_penny_jar, full_house_crowd. Patrons that only pay
  for Two Pair, Three of a Kind only, Four of a Kind, Straight, Flush, High Card or 3 or fewer cards are worth 0 (-1).
- Garnish, Special, Stamp and House Pass support is not part of the contract (bot picks those itself). Useful for a
  Full House play: Zesty, Sweet, Silver, Gold, Rainbow, Encore Stamps on the 5 scoring cards, plus Feast Platter
  (levels Full House and Four of a Kind) and level_full_house Menu Recipes.

## Results (100 runs, 3 samples at different settings)
- Win rate about 29 to 36 percent (median death Night 7). Last run: deaths N4 1%, N5 7%, N6 20%, N7 24%, N8 19%, won 29%.
- Clear rate per Night (last run): N1 to N3 100%, N4 99%, N5 93%, N6 78%, N7 55%, N8 60% of those who got there.
- Hands played: Pair 43%, Two Pair 20%, Straight 9%, Full House 7.7%, High Card 7%, Three of a Kind 6.6%, Flush 6%.
- Full House level reaches about 1 per run; Menu Recipes used about 5.6 per run; 0.1 rerolls per run (the bot hardly rerolls).
- Most bought (runs of 100): the_regular 100, pair_bonds 31, regulars_round 30, pair_parade 30, big_portions 30, lucky_dice 28,
  good_company 28, tasting_menu 27, steady_hand 27, fair_share 26, threes_company 25, rising_dough 25. house_special only 8 to
  14 runs and kitchen_duo about 20: they are simply rarely offered.

## Findings
- A Full House is a rare hand even with the keepRule: it shows up in under 8 percent of plays. The run is carried by Pair and Two
  Pair plus the "contains a Pair" Patrons, so this build plays more like the Pair build with a few Full House spikes.
  Chasing the rule draw is picked by the bot in under 1 percent of discards (flush and straight draws win its rollouts).
  Full House Patrons (+22 Mult, +110 Chips) look fine in value but are not seen often enough to anchor a run.
- 85 to 91 percent of deaths are on Boss Rounds. Top killers: flat_mult, stale_bread, thin_chips, big_tab, house_rules.
- Full House Crowd is named Full House but is a x1.13 per other Patron scaler tagged "scaling", not a Full House Patron.
- With a penalty of only -0.7 the bot still bought lone_wolf, color_matcher and rowdy_bunch often (it fills empty slots);
  -1 keeps those out. Slow scalers (estate_sale, stack_of_plates, good_company, house_tab, night_owl) have the best win rates
  among common buys and nothing seems broken or overpowered. flush_fan has the highest lift (about +0.7) but is bought in only 4 percent
  of runs, which is worth a look from whoever balances flush.
