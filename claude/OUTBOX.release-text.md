## Release readiness for text (2026-11-30)
- Scan: every string literal in src (outside Tests) checked for alcohol, drug, gambling, violence, insult and reference game words. Clean apart from two soft lines, now reworded: Lights Out flavor "One shot in the dark" (now "One try in the dark"), tutorial "Tips are money" (now "Tips are coins").
- Left alone on purpose: "goblet" (a drawn card shape in SetFaceTheme, a trophy cup), "die" (rolling dice in an event and minigame, no money), "Smoke" (chimney frame name), poker (hand names only).
- Paid items: Store items are all fixed and cosmetic or convenience. Packs cost Tips only (existing test). One More Round (Robux revive) is a convenience item; decide whether it should be allowed on Daily or Weekly boards.
- Prompt banned word test (mugs): no longer reproduces, tools/patron_art/prompts.json has no mug, tankard, stein or ale word now.
- New test: src/Shared/Tests/BannedWordTests.lua, hooked in EngineTests after ShopkeeperActsTests. Scans string literals in src (skips ids with underscores and filter list lines) and the store copy files.
- New copy: claude/launch-art/store-*.txt (title, short 132 chars, long, 8 features, tags, update notes, age questionnaire checklist). Title is The Gilded Knave (claude/LAUNCH.md and LAUNCH-ASSETS.md still say Wildcard Tavern in places).
- Suite: 2279 passed, 1 failed. The failure is "Badges: real Roblox badge awards skip every missing id" (a BadgeIds change by another agent), not from this job.
