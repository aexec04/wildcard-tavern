# Straight build notes

Profile: tools/sim/builds/straight.lua. Run: `texlua tools/run_sim.lua --bot build --build straight --runs 200 --jobs 8`.

## What pays for a Straight
- Patrons: straight_shooter (+18 Mult, Straight or Straight Flush), long_road (+12 Mult, Straight only), stair_climber (+80 Chips),
  ladder_builder (+2 Mult per scoring card), royal_road (x2 Mult with an Ace), steady_hand (+5 Mult on exactly 5 cards).
- Half-pay: flush Patrons (flush_fan, all_matching, full_palette) only fire on a Straight Flush, which is 0.2% of plays.
- Never pay: every pair Patron (a Straight has no pairs), small_plate, lone_wolf. The profile penalises them.
- Menu Recipes: level_straight and level_straight_flush, plus row_platter (Straight and Three of a Kind). Upsell, Downsize and Round Up
  shift ranks and help close a run. House Passes that help: Late Kitchen, Double Shift (more draws). No Garnish, Special or Stamp is tied to rank order.
- Base scores: Straight 30 chips x 4 mult, Straight Flush 100 x 8 (Scoring.HandBase).

## Results (200 runs, standard difficulty, stake 1, seed 7)
Clear rate per Night: N1-N3 100%, N4 99.5%, N5 87.4%, N6 68.4%, N7 69.7%, N8 77.1%. Win rate 32.0%.
Seeds 1: 27.5% to 31.5% win across tuning variants (run to run noise is about 3 points).
Control (_baseline, no preference): 39.5% win. The Straight build is about 8 points BELOW the no-preference bot.

## What the bot buys most
Pick rate across runs: the_regular (starter), lantern_lighter, efficient_service, lighthouse_keeper, spare_shuffle, steady_hand, rising_dough,
regulars_chair, house_tab, slow_cooker. Direct straight Patrons were bought in only 16 to 25% of runs, mostly because the shop does not offer them.
Scalers (bread_starter, estate_sale, stack_of_plates) had the highest win rates (51 to 56%) of anything it bought.

## Balance findings
1. Straights are hard to land. Even with straight draws chased on 35% of discards, Straight is only 12.8% of hands played (Two Pair 29.7%, Pair 23.6%,
   High Card 14.6%). Straight Flush is 0.2%.
2. Forcing the straight Patrons made the bot worse: weighting them x4 gave a 20% win rate, x2 gave 32%, x1 gave 27.5% (noise included). Each buy
   displaces a scaling Patron, and a +12 Mult Patron that fires on about 13% of hands is weaker than a flat scaler.
3. Straight Shooter, Stair Climber and Long Road each have the best clear lifts only when the bot actually hits a Straight. Long_road (+12, Straight only)
   is strictly worse than Straight Shooter (+18, Straight and Straight Flush) at the same price 6: consider moving Long Road to +20 or giving it a ladder.
4. Straight leveling is strong per level but the recipe supply is the limit: only about 3.4 hand levels per run, and the Straight build spreads them
   across Straight (182 level-ups in 200 runs) and Straight Flush (148).
5. The bot only discards when its best play is below the round pace (Sim.playRound), so a build that needs 2 to 3 discards per hand is not modelled well.
   A human would discard-hunt more, so the 32% is a floor for a skilled straight player. The keepRule duplicates the framework's own straightDraw
   (the "rule" draw never wins a tie), so it changes nothing measurable.
6. Nothing looks broken or overpowered: scalers (bread_starter, estate_sale, stack_of_plates, house_tab) lead every build's pick list and win rates, which is the
   thing to watch.
