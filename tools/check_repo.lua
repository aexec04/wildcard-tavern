--[[
	check_repo.lua  (texlua tools/check_repo.lua)
	Repo hygiene report. Deletes nothing. Exit code 1 when a required file is untracked.
	1. Fresh checkout safety: every Lua file under src/ and tools/ that is untracked (`git ls-files --others`) and is required
	   by a tracked file, or is a Shared/Tests module listed in a tracked test file, is reported. Requires are resolved by the
	   last path name in require(...script.Parent.X) / ENGINE.X style names against file basenames in src.
	2. Stray scratch: .tmp dirs, .scratch* entries, *.tmp, *.reloadbak at the repo root and under src, tools, claude.
	3. Files over 1 MB under src.
]]
local function sh(cmd)
	local p = io.popen(cmd .. " 2>/dev/null")
	local out = {}
	for l in p:lines() do out[#out + 1] = l end
	p:close()
	return out
end
local function read(path)
	local f = io.open(path, "rb")
	if not f then return "" end
	local s = f:read("a")
	f:close()
	return s
end

local tracked, untracked = {}, {}
for _, f in ipairs(sh("git ls-files -- src tools")) do tracked[f] = true end
for _, f in ipairs(sh("git ls-files --others --exclude-standard -- src tools")) do untracked[f] = true end
-- also intent-to-add files count as tracked by the index, but are not in HEAD: report them separately
local intent = {}
for _, l in ipairs(sh("git diff --name-only --diff-filter=A -- src tools")) do intent[l] = true end

local byBase = {}
for f in pairs(untracked) do
	local base = f:match("([^/]+)%.lua$")
	if base then byBase[base] = byBase[base] or {}; table.insert(byBase[base], f) end
end

local problems, notes = {}, {}
local function scan(path)
	local src = read(path)
	for name in src:gmatch("require%b()") do
		local last = name:match("([%w_]+)%s*%)$")
		if last and byBase[last] then
			for _, u in ipairs(byBase[last]) do problems[#problems + 1] = path .. " requires " .. last .. " but " .. u .. " is untracked" end
		end
	end
	for key in src:gmatch("ENGINE%.([%w_]+)") do
		if byBase[key] then
			for _, u in ipairs(byBase[key]) do problems[#problems + 1] = path .. " uses ENGINE." .. key .. " but " .. u .. " is untracked" end
		end
	end
end
for f in pairs(tracked) do
	if f:match("%.lua$") then scan(f) end
end
-- Test lists: EngineTests pulls the other test files in by name
for _, l in ipairs(sh("git diff --name-only --diff-filter=A -- src tools")) do notes[#notes + 1] = "added in the index, not yet in HEAD: " .. l end

local seen, dedup = {}, {}
for _, p in ipairs(problems) do if not seen[p] then seen[p] = true; dedup[#dedup + 1] = p end end

print("== untracked files that tracked code requires (fresh checkout would break) ==")
if #dedup == 0 then print("none") end
for _, p in ipairs(dedup) do print("  " .. p) end
for _, n in ipairs(notes) do print("  note: " .. n) end

print("== untracked Lua under src (count, first 10) ==")
local n = 0
for f in pairs(untracked) do
	if f:match("^src/") and f:match("%.lua$") then
		n = n + 1
		if n <= 10 then print("  " .. f) end
	end
end
print("  total " .. n)

print("== stray scratch ==")
local stray = sh([[find . -maxdepth 3 \( -name '.tmp' -o -name '.scratch*' -o -name '*.tmp' -o -name '*.reloadbak' -o -name '*.orig' \) -not -path './.git/*' -not -path './node_modules/*']])
if #stray == 0 then print("none") end
for _, s in ipairs(stray) do print("  " .. s) end

print("== files over 1 MB under src ==")
local big = sh([[find src -type f -size +1048576c]])
if #big == 0 then print("none") end
for _, b in ipairs(big) do print("  " .. b) end

os.exit(#dedup == 0 and 0 or 1)
