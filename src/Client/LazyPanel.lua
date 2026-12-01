--[[
	Client/LazyPanel.lua
	Builds an account panel on its first open instead of at startup (the Menu carried every panel's instances). wrap(id, init)
	returns a function with the panel's own signature: it registers the opener under `id` at once (PanelTabs and OverlayManager.open
	work as before), and the first click on the panel's open button, or the first OverlayManager.open(id), runs the real init with
	a stand-in open button, then calls the open handler the panel registered. A second open never rebuilds. The built panel
	re-registers its own opener and close function, which replace the stand-in.
	  wrap(id, init, buttons, alsoIds)
	    init(deps)  the panel's constructor
	    buttons     the deps field (or a list of fields) holding the open button(s); default "openButton". Each gets the stand-in while
	                building, and a click on the real one builds first.
	    onHover     optional function run on the first hover or press of a real button (starts art loads early)
	    alsoIds     other OverlayManager ids that the built init registers (a group such as the Collection registers several): until
	                built, opening one of them builds the group and then opens that id for real.
]]

local OverlayManager = require(script.Parent.OverlayManager)

local LazyPanel = {}

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local pending = {} -- builders not built yet, in registration order (idle prefetch)
local registry = {} -- id -> build function of every wrapped panel (LazyPanel.build)
local lastInput = 0
pcall(function() UserInputService.InputBegan:Connect(function() lastInput = os.clock() end) end)

-- Idle prefetch of the small panels (Store, Quests, Daily Rewards, Season) so their first open is instant: starts `after` seconds
-- after the call, builds ONE panel at a time, and only when the player has not touched anything for 1.5 s; the next waits 0.5 s.
-- A big tree (the Collection) is never prefetched here. Calling it twice does nothing.
local prefetching = false
local playStarted = false
-- Add a build that is not a panel (the Round Select cards): `afterPlay` entries wait until the first Play press, so the Menu stays light.
function LazyPanel.addPrefetch(id, build, afterPlay, isBuilt)
	pending[#pending + 1] = { id = id, build = build, built = isBuilt or function() return false end, afterPlay = afterPlay == true }
end
function LazyPanel.playPressed() playStarted = true end
-- Build a wrapped panel now (no open): false when no panel is wrapped under that id. A built panel is never rebuilt.
function LazyPanel.build(id)
	local fn = registry[id]
	if not fn then return false end
	fn()
	return true
end
function LazyPanel.startPrefetch(after)
	if prefetching then return end
	prefetching = true
	task.spawn(function()
		task.wait(after or 8)
		while #pending > 0 do -- ends when every entry is built; entries that wait for Play keep the loop alive
			local pick
			for i, e in ipairs(pending) do
				if not e.afterPlay or playStarted then pick = i break end
			end
			if pick and os.clock() - lastInput >= 1.5 then
				local entry = table.remove(pending, pick)
				if not entry.built() then
					local t0 = os.clock()
					pcall(entry.build)
					if RunService:IsStudio() then print(string.format("[LazyPanel] prefetched %s in %d ms", entry.id, math.floor((os.clock() - t0) * 1000 + 0.5))) end
				end
				task.wait(0.5)
			else
				task.wait(0.5)
			end
		end
	end)
end

function LazyPanel.wrap(id, init, buttons, alsoIds, onHover, prefetch)
	local keys = type(buttons) == "table" and buttons or { buttons or "openButton" }
	return function(deps)
		local built, handler, api = false, nil, nil
		local standIn = { MouseButton1Click = { Connect = function(_, fn) handler = fn end } }
		local over = {}
		for _, key in ipairs(keys) do
			if deps[key] ~= nil then over[key] = standIn end
		end
		local proxy = setmetatable(over, { __index = deps })
		local function build()
			if built then return end
			built = true
			api = init(proxy)
		end
		local function open()
			local t0, was = os.clock(), built
			pcall(function() require(script.Parent.PerfReport).mark(id) end) -- Studio only
			build()
			if handler then handler() end
			if not was and RunService:IsStudio() then print(string.format("[LazyPanel] %s first open: built and shown in %d ms", id, math.floor((os.clock() - t0) * 1000 + 0.5))) end
		end
		registry[id] = build
		if prefetch then pending[#pending + 1] = { id = id, build = build, built = function() return built end, afterPlay = prefetch == "afterPlay" } end
		OverlayManager.registerOpener(id, open)
		for key in pairs(over) do
			deps[key].MouseButton1Click:Connect(open)
			if onHover then -- optional early start (Collection art): the first hover or press of a real button
				local b = deps[key]
				pcall(function() b.MouseEnter:Connect(onHover) end)
				pcall(function() b.MouseButton1Down:Connect(onHover) end)
			end
		end
		for _, other in ipairs(alsoIds or {}) do
			local busy = false
			OverlayManager.registerOpener(other, function()
				if busy then return end -- the group did not register this id itself: do nothing rather than loop
				busy = true
				build()
				pcall(OverlayManager.open, other)
				busy = false
			end)
		end
		return { build = build, id = id, api = function() return api end }
	end
end

return LazyPanel
