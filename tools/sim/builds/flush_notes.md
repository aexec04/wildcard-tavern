# Flush build notes

Profile: tools/sim/builds/flush.lua (hands Flush 1.0 and Straight Flush 1.1, playBias 0.35, recipeHand Flush,
keepRule keeps the most common suit, highest rank sum on ties).

## Engine support for Flush plays (found by reading the engine)
- Patrons that pay on Flush: flush_fan (+80 chips), all_matching (+18 mult if hand contains a Flush), full_palette (x1.5, Flush or Straight Flush),
  full_suit_feast (x1.5 at 4+ same suit), color_matcher (+20 chips, same colour), sand_merchant (1 Tip per Flush, plain Flush only).
- Suit specialists, +3 mult per scoring card of one suit: suit_yourself (Hearts), sparkling_service (Diamonds), rowdy_bunch (Clubs), sharp_dressed (Spades).
  Only one suit fires, so the profile rewards the first one and discounts a second.
- Penalised: suit_sampler (pays per different suit, a Flush has one), all Patrons tagged pairs, straight or ranks without a flush tag.
- Recipes: level_flush and level_straight_flush Menu Recipes, suit_platter (levels both), suit_swap and suit_flip (re-suit cards), house_blend_order
  (House Blend garnish, counts as every suit, so it completes any Flush). Whole Menu Upgrade also helps.
- Scoring base: Flush 40 chips x 5 mult, Straight Flush 100 x 8. Flush Patrons are the only multipliers aimed at it.

## Results (flaky sandbox, so small samples; standard deck and difficulty, Nights are all three rounds cleared)
Final settings, 24 runs (seeds 100 to 123): N1-N3 100%, N4 96%, N5 91%, N6 62%, N7 69%, N8 78%.
First settings (lower bonuses, playBias 0.25), 25 runs: N1-N4 100%, N5 92%, N6 87%, N7 60%, N8 83%.
_baseline control, 20 runs: N1-N5 100%, N6 75%, N7 60%, N8 67%.
Difference between flush and baseline is inside the noise. A 10 run check (seed 1) gave win 40%, and 4 seeds of 10 gave 40 to 60% wins.
200 runs were not completed: the shell tool here kills commands after roughly 10 to 50 seconds, so I ran 4 parallel workers of 5 to 8 runs.

Hands played (10 run sample): Two Pair 27%, Pair 23%, High Card 21%, Flush 11%, Three of a Kind 7%, Straight 6%, Full House 5%, Straight Flush 0.2%.
So the bot plays a Flush in about 1 hand in 9. It chases flush draws about half of its discards but rarely lands them, so it falls back to Pair and Two Pair.

## What it buys
the_regular (every run), lantern_lighter, good_company, rising_dough, lone_wolf, house_tab, the_apprentice. Flush Patrons appear in roughly 10 to 25 percent of runs
each (rowdy_bunch, sparkling_service, full_suit_feast, color_matcher, flush_fan, all_matching, full_palette). It also still buys pair Patrons (twin_spoons, regulars_round,
double_down) because the neutral probe gain outweighs the penalty; a stronger penalty (-1) would block them.

## Balance findings
- A flush build is not stronger than the no preference bot: it does not clear more Nights. Flush chasing costs hands without much payoff, since 5 matching cards
  from 8 is rare without suit conversion.
- Straight Flush is almost never reached (0.2% of hands) yet Straight Flush levels appear in the level counts, because Suit Platter and Whole Menu levels count both.
- full_palette and all_matching stack (+18 mult and x1.5), but their appearance rate in the shop is low, so the engine never feels like a Flush engine.
- suit_swap and suit_flip are the only deliberate way to build a Flush deck; the bot does not use them for that (framework contract has no hook), which likely
  understates a human Flush build.
- Nothing looked broken. N6 (first boss Night) is where flush runs die most.
