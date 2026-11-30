-- Release readiness for text: no banned word in any string literal under src (outside Tests), and the launch copy
-- files under claude/launch-art stay clean and inside the store limits. Pure source scans: they need io and quietly
-- stop in Studio, where there is no io library (the registry walks live in EngineTests "Safety: no risky word ...").
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end

-- Whole words only. Alcohol, tobacco and drugs, real-money gambling framing, violence, insults, the reference game.
local BANNED = {
	"balatro",
	"ale", "ales", "beer", "beers", "wine", "wines", "whiskey", "whisky", "rum", "liquor", "booze", "drunk", "tipsy", "cocktail", "cocktails",
	"vodka", "tankard", "tankards", "stein", "steins", "mug", "mugs", "keg", "kegs",
	"cigar", "cigars", "cigarette", "cigarettes", "tobacco", "smoking", "drug", "drugs",
	"gamble", "gambler", "gambling", "gambled", "wager", "wagers", "jackpot", "casino", "lottery", "roulette",
	"kill", "kills", "killed", "killing", "blood", "bloody", "murder", "corpse", "stab", "slay", "skull", "skulls", "gun", "guns", "death", "suicide",
	"stupid", "idiot", "dumb", "loser",
}

local function lowerHasWord(lower, word)
	return lower:find("%f[%a]" .. word .. "%f[%A]") ~= nil
end

local function firstBanned(text)
	local lower = text:lower()
	for _, w in ipairs(BANNED) do
		if lowerHasWord(lower, w) then return w end
	end
	return nil
end

-- the string literals on one line, comment removed (a "--" inside a literal is rare enough to ignore).
-- Lua patterns have no alternation, so walk the line by hand.
local function literals(line)
	local code = line:gsub("%-%-.*$", "")
	local out, i, n = {}, 1, #code
	while i <= n do
		local c = code:sub(i, i)
		if c == '"' or c == "'" then
			local j, buf = i + 1, {}
			while j <= n do
				local d = code:sub(j, j)
				if d == "\\" then buf[#buf + 1] = code:sub(j, j + 1); j = j + 2
				elseif d == c then break
				else buf[#buf + 1] = d; j = j + 1 end
			end
			out[#out + 1] = table.concat(buf)
			i = j + 1
		else
			i = i + 1
		end
	end
	return out
end

local function readAll(path)
	local f = io.open(path, "r")
	if not f then return nil end
	local text = f:read("a"); f:close()
	return text
end

table.insert(tests, { name = "Banned words: no string literal in src holds an alcohol, drug, gambling, violence, insult or reference game word", fn = function()
	if not (io and io.popen) then return end
	local p = io.popen("find src -name '*.lua' -not -path '*/Tests/*' 2>/dev/null")
	if not p then return end
	local files = {}
	for l in p:lines() do files[#files + 1] = l end
	p:close()
	if #files == 0 then return end
	expectTrue(#files > 100, "found the source files: " .. #files)
	for _, path in ipairs(files) do
		local n = 0
		for line in io.lines(path) do
			n = n + 1
			-- the filter lists themselves must name the words
			if not (line:find("BANNED", 1, true) or line:lower():find("banned", 1, true)) then
				for _, body in ipairs(literals(line)) do
					-- internal ids and art keys (stranger_wager) are never shown; player text has spaces or capitals
					local isKey = body:find("_", 1, true) and body:find("^[%w_%.]+$") ~= nil
					local bad = (not isKey) and firstBanned(body) or nil
					expectTrue(bad == nil, path .. ":" .. n .. " holds banned word '" .. tostring(bad) .. "': " .. body:sub(1, 80))
				end
			end
		end
	end
end })

-- the store page copy: claude/launch-art/*.txt
local COPY = {
	title = "claude/launch-art/store-title.txt",
	short = "claude/launch-art/store-short-description.txt",
	long = "claude/launch-art/store-long-description.txt",
	features = "claude/launch-art/store-features.txt",
	tags = "claude/launch-art/store-tags.txt",
	notes = "claude/launch-art/store-update-notes.txt",
	age = "claude/launch-art/store-age-questionnaire.txt",
}

table.insert(tests, { name = "Banned words: the store page copy exists, is clean, has no dashes, and keeps to the limits", fn = function()
	if not (io and io.open) then return end
	if not io.open(COPY.title, "r") then return end -- not run from the repo root
	local texts = {}
	for key, path in pairs(COPY) do
		local text = readAll(path)
		expectTrue(text ~= nil and #text > 0, path .. " exists")
		texts[key] = text
		-- the age checklist names the categories it answers ("Gambling: none"), so only the dash rule applies to it
		expectTrue(key == "age" or firstBanned(text) == nil, path .. " holds banned word '" .. tostring(firstBanned(text)) .. "'")
		expectTrue(not text:find("\226\128\148", 1, true) and not text:find("\226\128\147", 1, true), path .. " has an em or en dash")
	end
	local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	expectTrue(trim(texts.title) == "The Gilded Knave", "the title is the GameName")
	expectTrue(#trim(texts.short) <= 160 and #trim(texts.short) >= 80, "short description is 80 to 160 characters: " .. #trim(texts.short))
	expectTrue(not trim(texts.short):find("\n", 1, true), "short description is one line")
	expectTrue(#texts.long <= 1000, "long description fits the 1000 character box: " .. #texts.long)
	local bullets = 0
	for line in texts.features:gmatch("[^\n]+") do
		if line:find("^%- ") then bullets = bullets + 1 end
	end
	expectTrue(bullets == 8, "eight feature bullets, found " .. bullets)
	local tags = 0
	for _ in texts.tags:gmatch("[^,\n]+") do tags = tags + 1 end
	expectTrue(tags >= 5 and tags <= 20, "tags count: " .. tags)
	expectTrue(not texts.long:lower():find("pay to win", 1, true) or texts.long:lower():find("no pay to win", 1, true), "never claims pay to win")
end })

return tests
