--[[
	run_tests_local.lua
	Runs the engine test suite with a *plain* Lua interpreter (lua5.1+),
	no Roblox or Rojo required. This is only possible because the engine
	modules (src/Shared/Engine/*) and the tests (src/Shared/Tests/*) avoid
	any Roblox-specific APIs.

	Usage:
		texlua tools/run_tests_local.lua [flags]        (or lua5.3 tools/run_tests_local.lua)

	Flags (all optional; no flag runs everything, the same as always):
		--times            after the run, list the 25 slowest tests, the 10 slowest test files and the stage timings
		--filter <text>    run only tests whose name contains <text> (plain, case blind). Repeat the flag to OR several.
		--file <name>      run only tests defined in a test file whose name contains <name> (EngineTests, FakeGui, MapScene ...)
		--fast             also skip the slow sims and audits (names with seeded, seeds, audit, soft lock hunt, repeated
		                   runs, fuzz, sim, pack odds, balance) and the source lints
		--full-studio      run EVERY test again in the no io Studio pass (the default re-runs only tests that can tell the
		                   difference, see below)
		--lint             run the source lints even with --filter, --file or --fast
		--list             print the selected test names and exit (no tests run)
	--filter and --file skip the source lints unless --lint is given. Exit code is 1 on any failure.

	Speed notes: files read by the source text tests are read once (io.open on a read-only path is served from memory;
	any write, remove or rename of that path drops it), FakeGui.load compiles each client file once per run, and the
	Studio pass (no io, load, loadfile, dofile, package) re-runs only the tests that name those globals or touched them
	while running in the main pass. A test that touches none of them cannot behave differently without them.

	How it works: Roblox scripts use `require(script.Parent.Something)`,
	where `script` is a special instance object Roblox injects. Plain Lua
	has no such thing, so this file builds a tiny fake `script` object that
	mirrors the real one closely enough (Parent navigation + child lookup by
	filename) for our module tree, and points `require` at it.
]]

-- ===== Flags =====
local OPT = { filters = {}, files = {} }
do
	local i = 1
	while arg and arg[i] do
		local a = arg[i]
		if a == "--times" then OPT.times = true
		elseif a == "--fast" then OPT.fast = true
		elseif a == "--full-studio" then OPT.fullStudio = true
		elseif a == "--lint" then OPT.lint = true
		elseif a == "--list" then OPT.list = true
		elseif a == "--filter" or a == "--file" then
			i = i + 1
			if not arg[i] then io.stderr:write("run_tests_local: " .. a .. " needs a value\n") os.exit(2) end
			local into = a == "--filter" and OPT.filters or OPT.files
			into[#into + 1] = arg[i]:lower()
		else
			io.stderr:write("run_tests_local: unknown flag " .. a .. " (see the header of tools/run_tests_local.lua)\n")
			os.exit(2)
		end
		i = i + 1
	end
end
local SUBSET = #OPT.filters > 0 or #OPT.files > 0
local T0 = os.clock()
local stageTimes = {}
local function stage(name, since) stageTimes[#stageTimes + 1] = { name, os.clock() - since } end

-- Roblox's Luau dialect adds a few extra stdlib functions on top of vanilla
-- Lua (e.g. table.find). Polyfill the ones our engine code uses so it can
-- run under a plain `lua5.x` interpreter too.
math.clamp = math.clamp or function(v, lo, hi) return math.max(lo, math.min(hi, v)) end
if not table.find then
	table.find = function(t, value)
		for i, v in ipairs(t) do
			if v == value then
				return i
			end
		end
		return nil
	end
end

-- Color3 is a Roblox datatype global. Our engine code only ever uses
-- Color3.fromRGB(...) as opaque cosmetic data (CosmeticSets/Palette) -- it's never
-- inspected or math'd on in engine logic -- so a minimal stand-in is
-- enough to let this run outside Roblox.
if not Color3 then
	Color3 = {
		fromRGB = function(r, g, b)
			return { r = r, g = g, b = b }
		end,
	}
end

-- ===== Speed shims (main pass only; the Studio pass hides all of these) =====
-- `touched` is set whenever code reaches for io, load, loadfile, dofile, package or loadstring; the Studio pass re-runs
-- exactly the tests that did (plus any whose body names them).
local touched = false
local realIo, realLoad, realLoadfile, realDofile = io, load, loadfile, dofile
local fileCache = {}

local function readFully(path)
	local c = fileCache[path]
	if c == nil then
		local f = realIo.open(path, "rb")
		if f then
			c = f:read("a")
			f:close()
		end
		if type(c) ~= "string" then
			return nil -- missing file or a directory: the caller falls back to the real io
		end
		fileCache[path] = c
	end
	return c
end

local Handle = {}
Handle.__index = Handle
local function readOne(self, fmt)
	local s, pos = self.s, self.pos
	if type(fmt) == "number" then
		if fmt == 0 then return pos <= #s and "" or nil end
		if pos > #s then return nil end
		self.pos = pos + fmt
		return s:sub(pos, pos + fmt - 1)
	end
	fmt = tostring(fmt):gsub("^%*", ""):sub(1, 1)
	if fmt == "a" then
		self.pos = #s + 1
		return s:sub(pos)
	elseif fmt == "l" or fmt == "L" then
		if pos > #s then return nil end
		local nl = s:find("\n", pos, true)
		local line
		if nl then
			line = s:sub(pos, fmt == "L" and nl or nl - 1)
			self.pos = nl + 1
		else
			line = s:sub(pos)
			self.pos = #s + 1
		end
		return line
	elseif fmt == "n" then
		local a, b = s:find("^%s*[%+%-]?%d*%.?%d*[eE]?[%+%-]?%d*", pos)
		local v = a and tonumber((s:sub(a, b):gsub("^%s+", "")))
		if v then self.pos = b + 1 end
		return v
	end
	error("bad argument #1 to 'read' (invalid format)", 3)
end
function Handle:read(...)
	if self.closed then error("attempt to use a closed file", 2) end
	local n = select("#", ...)
	if n == 0 then return readOne(self, "l") end
	local out = {}
	for i = 1, n do
		local v = readOne(self, (select(i, ...)))
		out[i] = v
		if v == nil then break end
	end
	return table.unpack(out, 1, n)
end
function Handle:lines(...)
	local fmts = table.pack(...)
	return function()
		if fmts.n == 0 then return readOne(self, "l") end
		return self:read(table.unpack(fmts, 1, fmts.n))
	end
end
function Handle:seek(whence, off)
	whence, off = whence or "cur", off or 0
	local base = whence == "set" and 0 or whence == "end" and #self.s or self.pos - 1
	self.pos = math.max(0, base + off) + 1
	return self.pos - 1
end
function Handle:close() self.closed = true return true end
function Handle:flush() return self end
function Handle:setvbuf() return true end
function Handle:write() return nil, "Bad file descriptor", 9 end

local ioProxy = setmetatable({}, { __index = function(_, key)
	touched = true
	return realIo[key]
end })
ioProxy.open = function(path, mode)
	touched = true
	if type(path) == "string" and (mode == nil or mode == "r" or mode == "rb") then
		local s = readFully(path)
		if s then return setmetatable({ s = s, pos = 1 }, Handle) end
	elseif type(path) == "string" then
		fileCache[path] = nil
	end
	return realIo.open(path, mode)
end
ioProxy.lines = function(path, ...)
	touched = true
	if type(path) == "string" and select("#", ...) == 0 then
		local s = readFully(path)
		if s then return setmetatable({ s = s, pos = 1 }, Handle):lines() end
	end
	return realIo.lines(path, ...)
end
ioProxy.type = function(f)
	touched = true
	if getmetatable(f) == Handle then return f.closed and "closed file" or "file" end
	return realIo.type(f)
end
ioProxy.popen = function(cmd, mode)
	touched = true
	if type(cmd) == "string" and (cmd:find(">", 1, true) or cmd:find("%f[%w]rm%f[%W]") or cmd:find("%f[%w]mv%f[%W]")
		or cmd:find("tee", 1, true) or cmd:find("sed -i", 1, true) or cmd:find("python", 1, true)) then
		fileCache = {}
	end
	return realIo.popen(cmd, mode)
end
io = ioProxy
local realOs = os
local osExecute, osRemove, osRename = os.execute, os.remove, os.rename
os.execute = function(...) fileCache = {} return osExecute(...) end
os.remove = function(p) fileCache[p] = nil return osRemove(p) end
os.rename = function(a, b) fileCache[a] = nil fileCache[b] = nil return osRename(a, b) end

-- load memo: the same source text with the same chunk name compiles once; later calls load the bytecode under the new env
local loadCache = {}
load = function(chunk, name, mode, env, ...)
	touched = true
	if type(chunk) ~= "string" or (mode ~= nil and mode ~= "t") then
		return realLoad(chunk, name, mode, env, ...)
	end
	local key = name or chunk
	local byName = loadCache[key]
	if not byName then byName = {} loadCache[key] = byName end
	local bytes = byName[chunk]
	if not bytes then
		local f, err = realLoad(chunk, name, "t")
		if not f then return nil, err end
		bytes = string.dump(f, false)
		byName[chunk] = bytes
	end
	if select("#", chunk, name, mode, env) >= 4 then
		return realLoad(bytes, name, "b", env)
	end
	return realLoad(bytes, name, "b")
end
loadfile = function(...) touched = true return realLoadfile(...) end
dofile = function(...) touched = true return realDofile(...) end
if loadstring then
	local realLoadstring = loadstring
	loadstring = function(...) touched = true return realLoadstring(...) end
end
if package then
	local realPackage = package
	package = setmetatable({}, { __index = function(_, k) touched = true return realPackage[k] end,
		__newindex = function(_, k, v) touched = true realPackage[k] = v end })
end

local SRC_SHARED = (arg and arg[0] and arg[0]:match("(.*)/tools/run_tests_local%.lua$") or ".") .. "/src/Shared"

local moduleCache = {}

local function makeProxy(path)
	return setmetatable({ __path = path }, {
		__index = function(_, key)
			if key == "WaitForChild" then
				return function(self, name)
					return self[name]
				end
			end
			if key == "Parent" then
				local parent = path:match("(.*)/[^/]+$")
				return makeProxy(parent or ".")
			end
			return makeProxy(path .. "/" .. key)
		end,
	})
end

-- FakeGui.load rewrites and compiles a client file on every call; compile each file once per run instead
local function speedUpFakeGui(fg)
	if type(fg) ~= "table" or type(fg.load) ~= "function" or type(fg.plainLua) ~= "function" then return end
	local original, compiled = fg.load, {}
	fg.load = function(path, env)
		touched = true
		local src = type(path) == "string" and readFully(path)
		if not src then return original(path, env) end
		local e = compiled[path]
		if not e or e.src ~= src then
			local f, err = realLoad(fg.plainLua(src), "@" .. path, "t")
			if not f then error("FakeGui.load " .. path .. ": " .. tostring(err), 2) end
			e = { src = src, bytes = string.dump(f, false) }
			compiled[path] = e
		end
		return realLoad(e.bytes, "@" .. path, "b", env)()
	end
end

local function loadModuleByPath(path)
	if moduleCache[path] then
		return moduleCache[path]
	end

	local fullPath = path .. ".lua"
	local env = setmetatable({
		script = makeProxy(path),
	}, { __index = _G })
	env.require = function(target)
		if type(target) == "table" and target.__path then
			return loadModuleByPath(target.__path)
		end
		error("run_tests_local shim: unsupported require() target")
	end

	local chunk, loadErr = realLoadfile(fullPath, "t", env)
	if not chunk then
		error("Could not load module at " .. fullPath .. ": " .. tostring(loadErr))
	end

	local result = chunk()
	if path:match("/Tests/FakeGui$") then speedUpFakeGui(result) end
	moduleCache[path] = result
	return result
end

local tLoad = os.clock()
local testsProxy = makeProxy(SRC_SHARED .. "/Tests/EngineTests")
local tests = loadModuleByPath(testsProxy.__path)

local TestRunner = loadModuleByPath(SRC_SHARED .. "/Tests/TestRunner")
stage("load modules and tests", tLoad)

-- ===== Selecting tests, timing them =====
local SIM_WORDS = { "seeded", "seeds", "audit", "soft lock hunt", "repeated runs", "fuzz", "sim", "pack odds", "balance" }
local function isSim(name)
	local n = name:lower()
	for _, w in ipairs(SIM_WORDS) do
		if n:find(w, 1, true) then return true end
	end
	return false
end

local function sourceOf(fn)
	local info = debug.getinfo(fn, "S")
	return info and info.source or "?", info
end

local function fileOf(fn)
	return (sourceOf(fn):match("([^/]+)%.lua$")) or "?"
end

local function selected(t)
	local name = t.name:lower()
	if #OPT.filters > 0 then
		local hit = false
		for _, f in ipairs(OPT.filters) do
			if name:find(f, 1, true) then hit = true break end
		end
		if not hit then return false end
	end
	if #OPT.files > 0 then
		local file, hit = fileOf(t.fn):lower(), false
		for _, f in ipairs(OPT.files) do
			if file:find(f, 1, true) then hit = true break end
		end
		if not hit then return false end
	end
	if OPT.fast and isSim(t.name) then return false end
	return true
end

local timings = {}
local failedMain = {} -- a test that failed in the main pass is always repeated in the Studio pass
local touchedTests = {} -- test name -> true when it reached for io/load/package in the main pass
local function timed(list, phase)
	local out = {}
	for _, t in ipairs(list) do
		out[#out + 1] = { name = t.name, fn = function()
			touched = false
			local t0 = os.clock()
			local ok, err = pcall(t.fn)
			timings[#timings + 1] = { name = t.name, file = fileOf(t.fn), secs = os.clock() - t0, phase = phase }
			if touched then touchedTests[t.name] = true end
			if not ok then
				if phase == "main" then failedMain[t.name] = true end
				error(err, 0)
			end
		end }
	end
	return out
end

local chosen = {}
for _, t in ipairs(tests) do
	if selected(t) then chosen[#chosen + 1] = t end
end
if OPT.list then
	for _, t in ipairs(chosen) do print(fileOf(t.fn) .. ": " .. t.name) end
	os.exit(0)
end

local tMain = os.clock()
print("Running Wildcard Tavern engine tests (plain Lua, no Roblox)...\n")
if SUBSET or OPT.fast then
	print(string.format("[subset] %d of %d tests selected%s", #chosen, #tests, OPT.fast and " (--fast: sims and audits skipped)" or ""))
end
local results = TestRunner.run(timed(chosen, "main"))
stage("main pass", tMain)

-- Studio pass. At Studio startup the same tests run under Luau, which has no io library (and no load, loadfile, dofile or
-- package). A test that reads source files must stop before the read (`if not io then return end`). Two tests once did
-- not: they passed here and failed only in Studio. So every test runs a second time on freshly loaded modules with those
-- libraries hidden; a failure here is a failure in Studio.
local STUDIO_HIDES = { io = true, load = true, loadfile = true, dofile = true, package = true, loadstring = true }
local studioCache = {}
local studioSrcLines = {}
local function loadStudioModule(path)
	if studioCache[path] then
		return studioCache[path]
	end
	local env = setmetatable({ script = makeProxy(path) }, { __index = function(_, key)
		if STUDIO_HIDES[key] then
			return nil
		end
		return _G[key]
	end })
	env.require = function(target)
		if type(target) == "table" and target.__path then
			return loadStudioModule(target.__path)
		end
		error("run_tests_local shim: unsupported require() target")
	end
	local chunk, loadErr = realLoadfile(path .. ".lua", "t", env)
	if not chunk then
		error("Could not load module at " .. path .. ".lua: " .. tostring(loadErr))
	end
	local result = chunk()
	studioCache[path] = result
	return result
end
-- A test needs the Studio re-run only if its body names a hidden global or it touched one while running above.
local function bodyMentionsHidden(fn)
	local source, info = sourceOf(fn)
	if source:sub(1, 1) ~= "@" or not info or info.linedefined < 1 then return true end
	local lines = studioSrcLines[source]
	if not lines then
		lines = {}
		local f = realIo.open(source:sub(2), "rb")
		if f then
			for l in f:lines() do lines[#lines + 1] = l end
			f:close()
		end
		studioSrcLines[source] = lines
	end
	if #lines == 0 then return true end
	for i = info.linedefined, math.min(info.lastlinedefined, #lines) do
		local l = lines[i]
		for hidden in pairs(STUDIO_HIDES) do
			local from = 1
			while true do
				local a, b = l:find(hidden, from, true)
				if not a then break end
				local before, after = l:sub(a - 1, a - 1), l:sub(b + 1, b + 1)
				if not before:match("[%w_%.:]") and not after:match("[%w_]") then return true end
				from = b + 1
			end
		end
	end
	return false
end
function TIMES_REPORT()
	local byFile, total = {}, 0
	for _, r in ipairs(timings) do
		byFile[r.file] = (byFile[r.file] or 0) + r.secs
		total = total + r.secs
	end
	local files = {}
	for f, s2 in pairs(byFile) do files[#files + 1] = { f, s2 } end
	table.sort(files, function(a, b) return a[2] > b[2] end)
	table.sort(timings, function(a, b) return a.secs > b.secs end)
	print(string.format("\n[times] test time %.1fs of %.1fs wall", total, os.clock() - T0))
	for _, s in ipairs(stageTimes) do print(string.format("[times] stage %6.2fs %s", s[2], s[1])) end
	for i = 1, math.min(25, #timings) do
		print(string.format("[times] %6.2fs %-6s %s: %s", timings[i].secs, timings[i].phase, timings[i].file, timings[i].name))
	end
	for i = 1, math.min(10, #files) do print(string.format("[times] file %6.2fs %s", files[i][2], files[i][1])) end
end
local tStudio = os.clock()
local studioRan, studioChecked, studioFailed = 0, 0, 0
local studioList = {}
for _, test in ipairs(loadStudioModule(testsProxy.__path)) do
	if selected(test) then
		studioChecked = studioChecked + 1
		if OPT.fullStudio or touchedTests[test.name] or failedMain[test.name] or bodyMentionsHidden(test.fn) then
			studioList[#studioList + 1] = test
		end
	end
end
for _, test in ipairs(timed(studioList, "studio")) do
	studioRan = studioRan + 1
	local ok, err = pcall(test.fn)
	if not ok then
		studioFailed = studioFailed + 1
		print("  [FAIL without io, as in Studio] " .. tostring(test.name) .. " -- " .. tostring(err))
	end
end
print(string.format("Studio pass (no io library): %d run, %d failed (%d tests checked; the other %d never touch io, load or package, so they cannot differ)", studioRan, studioFailed, studioChecked, studioChecked - studioRan))
stage("studio pass", tStudio)
if OPT.times then TIMES_REPORT() end
if studioFailed > 0 then
	os.exit(1)
end
if SUBSET or OPT.fast then
	if not OPT.lint then
		print("[lint] skipped (subset or --fast run; add --lint to run them)")
		os.exit(results.failed == 0 and 0 or 1)
	end
end

-- Source lint: every UIList/UIGrid layout in src/Client must set SortOrder.
local lintOk, lintFails = pcall(dofile, "tools/lint_sort_order.lua")
if lintOk and lintFails and lintFails > 0 then
	print("FAILED: " .. lintFails .. " layout(s) without SortOrder")
	os.exit(1)
end

-- Source lint: no player-facing text under 14px.
local textOk, textFails = pcall(dofile, "tools/lint_text_size.lua")
if textOk and textFails and textFails > 0 then
	print("FAILED: " .. textFails .. " label(s) under 14px")
	os.exit(1)
end

-- Source lint: no Lua 5.3 only syntax (goto, labels) that Luau rejects in Studio.
local luauOk, luauFails = pcall(dofile, "tools/lint_luau_syntax.lua")
if luauOk and luauFails and luauFails > 0 then
	print("FAILED: " .. luauFails .. " goto or label(s), not valid Luau")
	os.exit(1)
end

-- Source lint: no fade built from stacked graded-transparency Frames (they show as black lines).
local stripOk, stripFails = pcall(dofile, "tools/lint_stacked_strips.lua")
if stripOk and stripFails and stripFails > 0 then
	print("FAILED: " .. stripFails .. " stacked graded-transparency loop(s)")
	os.exit(1)
end

-- Source lint: a map local that shadows a local function (call a table value).
local shOk, shFails = pcall(dofile, "tools/lint_shadow_calls.lua")
if shOk and shFails and shFails > 0 then
	print("FAILED: " .. shFails .. " map local(s) shadow a local function")
	os.exit(1)
end

-- Source lint: top level local counts of the two hub scripts (200 limit guard).
local locOk, locFails = pcall(dofile, "tools/check_locals.lua")
if locOk and locFails and locFails > 0 then
	os.exit(1)
end

-- Source lint: a top-level local used before its declaration reads as a nil global (python3 required).
local ordRes = os.execute("python3 -I tools/check_order.py")
if ordRes == false or (type(ordRes) == "number" and ordRes ~= 0) then
	print("FAILED: top-level local used before its declaration")
	os.exit(1)
end

os.exit(results.failed == 0 and 0 or 1)
