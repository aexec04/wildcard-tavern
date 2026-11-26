# High Card build notes

Profile: tools/sim/builds/high_card.lua (hands = High Card only, playBias 0.6, recipeHand High Card, keepRule keeps the best card plus any J/Q/K/A, up to 3).

A High Card scores only its single top card, so the build wants flat Mult (Lone Wolf +25, The Regular, The Bard with 5 cards played, Repeat Customer x2.5 for repeating High Card), rank Patrons that hit the one scoring card (Ace of the House, VIP Table, Summit Guide), held-card Patrons (Lantern Lighter, House Favorite per held King), discard/hand Patrons (Discard Special, Spare Shuffle, Lighthouse Keeper, Final Bow, Overtime) and Single Serving (High Card +3 levels) or Snack Plate levels. Pair, Straight, Flush, Full House and Four of a Kind Patrons are penalised to -0.9.

Summary (small samples, host was heavily loaded so only 12 to 20 run batches fit; max-night 10, current uncommitted RunState curve):
- playBias 0.35, seeds 1,2,7 (60 runs): win 15 to 20%, median death Night 7, deaths N5 10 to 15%, N6 20 to 25%, N7 25 to 30%, N8 15 to 20%; High Card was 46% of hands played.
- playBias 0.6, seed 3 (12 runs): win 25%, median death Night 6, deaths N5 8%, N6 58%, N8 8%; High Card 69% of hands, no Night 1 to 4 deaths. Treat as +-15 points noise.
- Clear rate roughly: N1-N4 100%, N5 ~88%, N6 ~65%, N7 ~35%, N8 ~15%, win ~15 to 25%. Boss rounds cause 77 to 88% of deaths.
- An early single 20 run test on an older RunState curve gave 100% win, so the result depends strongly on the uncommitted curve.

Balance findings:
- High Card is a viable, near-winning build, matching Donny. Single Serving (+30 chips +3 mult per level via 3 levels) plus Lone Wolf makes High Card the cheapest hand to scale; High Card was the most levelled hand (25 to 35 levels over 20 runs vs 5 to 12 for others).
- Lone Wolf (+25 Mult on a 5 chip / 1 mult hand) is the key outlier: it multiplies the base mult by 26, far above what Pair Patrons give. Watch it if High Card wins climb.
- Boss rule "High Card hands score nothing" (BossRounds) and the High Card ban challenge are the counters; "face debuff" bosses also hurt this build.
- Bot still plays Two Pair about 15 to 20% of the time when it scores clearly higher, which is human-like.
- Could not measure per-Patron buy counts: the sim summary does not print them; try --patron-rates when the host is quiet.
