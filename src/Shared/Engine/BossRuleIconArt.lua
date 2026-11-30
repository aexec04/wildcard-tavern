--[[
	Shared/Engine/BossRuleIconArt.lua
	Maps boss rule id (BossRounds id) -> rbxassetid of a painted 128 px rule icon (transparent, readable at 40 px).
	Empty until the Mac queue watcher generates them (see the "Boss rule icons art" task in claude/QUEUE.md).
	Engine/BossRuleIcons.resolve uses an id from here when there is one and draws the vector badge otherwise.
	Keys to fill: every id in BossRounds.Definitions (frozen_hand, quiet_tavern and short_table first).
]]

return {
}
