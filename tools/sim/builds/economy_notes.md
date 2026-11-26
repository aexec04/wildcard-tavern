# Tips economy build notes

Run: `texlua tools/run_sim.lua --bot build --build economy --bank 20 --runs 200 --jobs 4`

## Banking rule
The profile contract has no bank field, so the banking floor is the run option `--bank N` (the bot never spends below N Tips).
Interest is 1 Tip per 5 held at round win, capped at 5 (10 with Nest Egg, +3 with the Savings Account pass), so 25 Tips held earns
the full +5 and 50 with Nest Egg earns +10. A human economy player sits at about 20 to 25. The profile also turns rerolls off.

## Tips and scaling sources found
- Pay Tips: tip_jar (+2 per win), big_spender (up to 3), nest_egg (cap 10), spare_change (1 per discard left), rainy_day_fund (up to 2),
  boss_bane (+6 per boss), savings_club (1 per 4 held, up to 4), quick_service (+5 for a 1-hand win), lucky_penny_jar (1 per Pair hand),
  sand_merchant (1 per Flush). House Passes: tip_stand (+1 per win), savings_account (cap +3), grand_opening (+15 once).
- Score from held Tips: tab_regulars (+1 Chip per Tip), penny_pincher (+1 Mult per 3 Tips).
- Grow over a run: slow_cooker, house_tab, regulars_chair, rising_dough, stack_of_plates, bread_starter, night_owl, veterans_table,
  cobweb_shelf, tasting_menu, estate_sale, pair_bonds, boon_keeper.
- patronBonus: nest_egg +1.0, scalers +0.5, held-Tip scorers +0.4, Tip earners +0.6 until 4 Patrons are owned, then -0.5 so they are
  the first to be sold. The contract gives no Night to patronBonus, so "sell late" is approximated by table size.

## Results (standard, 200 runs unless noted)
| setup | win rate |
| --- | --- |
| baseline, bank 0 | 39.5% |
| economy, bank 0 | 40.5% |
| economy, bank 10 (100 runs) | 58% |
| economy, bank 20 (100 runs) | 61% |
| baseline, bank 20 (100 runs) | 66% |
| economy, bank 20 (200 runs) | 64.5% |

Clear rate per Night for economy, bank 20 (200 runs, conditional on reaching the Night):
N1 100%, N2 98.5%, N3 98.5%, N4 98.5%, N5 95.3%, N6 91.8%, N7 87.4%, N8 88.4% (run ends at the Night 8 win). Median Tips at shop 32.

## Buys most (bank 20, 100 runs)
tasting_menu 41%, bread_starter 34%, rising_dough 34%, regulars_chair 33%, estate_sale 32%, stack_of_plates 31%, night_owl 30%,
slow_cooker 30%, tab_regulars 29%, nest_egg 25 runs. Best win rate when owned: night_owl 87%, estate_sale and stack_of_plates 84%,
tab_regulars 83%. Tip-only earners (tip_jar, savings_club, lucky_penny_jar) win 43 to 58% of runs they appear in, below the field.

## Balance findings
- Banking alone is the big lever: bank 0 to bank 20 lifts win rate from about 40% to 61-66%, with or without the economy bonuses.
  The plain baseline at bank 20 (66%) is as good as the economy profile (61-64%, within noise). Interest is overpowered or the shop
  is too stingy at bank 0: a bot that spends everything is punished far more than a human who saves would feel.
- Round-win interest at +5 per round dwarfs the Tip Patrons: tip_jar (+2 once per win) and savings_club lose to just holding Tips.
  Tip earners are weak picks once banking works; nest_egg (doubling the cap) is the only Tip Patron that clearly matters.
- Cheap, uncapped scalers (night_owl, estate_sale, stack_of_plates, bread_starter, slow_cooker) are the strongest buys at price 6 to 8.
  estate_sale rewards selling Patrons, which fits the sell-late plan.
- Nothing is broken: 0 soft-locks. Early Nights are nearly unlosable for this bot (N2 to N4 at 98.5%); the tail risk is Night 6 and 7.
- Limits: reroll off and a flat bank floor mean no big spend on Night 5 or later; a per-Night bank would need a framework field.
