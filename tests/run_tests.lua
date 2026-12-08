-- Disenchant Flips's tests: load the addon into the fake client (wow_stub.lua) the way the game does, then run each
-- test file. python3 tests/run.py runs this under Lua 5.1.
local HARNESS, ADDON = ...
local W = assert(loadfile(HARNESS .. "/wow_stub.lua"))()

-- the game reads the version from the .toc
local tocFiles = {}
for line in io.lines(ADDON .. "/DisenchantFlips.toc") do
	W.version = W.version or line:match("^## Version:%s*(%S+)")
	local file = line:match("^%s*([%w_%-]+%.lua)%s*$")
	if file then tocFiles[#tocFiles + 1] = file end
end
assert(tocFiles[1] == "DisenchantFlips.lua", "the .toc lists DisenchantFlips.lua first")

-- load the addon: every file the .toc lists, in that order, each chunk receiving (addonName, namespaceTable)
local namespace = {}
for _, file in ipairs(tocFiles) do
	local chunk = assert(loadfile(ADDON .. "/" .. file))
	chunk("DisenchantFlips", namespace)
end

local failures = 0
local function check(cond, msg)
	if cond then print("  ok   " .. msg) else failures = failures + 1; print("  FAIL " .. msg) end
end
local function lastChat(pat, plain)
	for i = #W.chat, 1, -1 do if W.chat[i]:find(pat, 1, plain) then return W.chat[i] end end
end

-- the enchanting materials as the fake client knows them: stackable, filed under keys with their item level (as
-- Forever files commodities; quick start, section 5)
local DF = _G.DisenchantFlips
for id, name in pairs(DF.Data.MATS) do W.items[id] = { name = name, commodity = true, ilvl = 10, sellPrice = 1, classID = 7 } end

print("== load")
W.fire("ADDON_LOADED", "DisenchantFlips")
W.fire("PLAYER_LOGIN")
local db = DisenchantFlipsDB
check(db ~= nil, "saved settings are made")
check(db.margin == 20, "the margin starts at 20% (the owner's choice)")
check(db.warmup == 180, "the warm-up starts at 3 minutes")
check(db.cutFaction == 5 and db.cutNeutral == 15, "the cuts start at 5% (your faction's house) and 15% (the neutral one)")
check(db.tooltip == true, "the tooltip lines start on")
db.margin = nil
W.fire("ADDON_LOADED", "DisenchantFlips")
check(db.margin == 20, "a setting an older build did not save is filled in")
W.fire("ADDON_LOADED", "SomeOtherAddon")
check(DisenchantFlipsDB == db, "another addon's ADDON_LOADED changes nothing")

print("== the name: Disenchant Flips (Enchant Helper until 0.3.0)")
local toc = io.open(ADDON .. "/DisenchantFlips.toc"):read("*a")
check(toc:find("## Title: Disenchant Flips", 1, true) and toc:find("## SavedVariables: DisenchantFlipsDB", 1, true), "the .toc: the title Disenchant Flips, the saved settings DisenchantFlipsDB")
check(_G.EnchantHelper == nil and _G.EnchantHelperDB == nil, "nothing left under the old name")
check(SLASH_DISENCHANTFLIPS1 == "/df" and SLASH_DISENCHANTFLIPS2 == "/disenchantflips" and SLASH_DISENCHANTFLIPS3 == "/eh", "the commands: /df, /disenchantflips, and the old /eh")
W.chat = {}
W.fire("PLAYER_LOGIN")
check(not lastChat("old Enchant Helper", true), "no old copy installed: nothing said")
W.loadedAddOns.EnchantHelper = true
W.fire("PLAYER_LOGIN")
check(lastChat("the old Enchant Helper is installed too", true) and lastChat("Interface\\AddOns\\EnchantHelper", true), "the old copy still installed: says so, and which folder to delete")
W.loadedAddOns.EnchantHelper = nil

print("== version: the .toc, the changelog and the game show the same number")
check(W.version and W.version:match("^%d+%.%d+%.%d+$") ~= nil, "the .toc has a MAJOR.MINOR.PATCH version: " .. tostring(W.version))
local logVersion, logEntries, logNoBuild = nil, {}, {}
local logFile = io.open(ADDON .. "/../CHANGELOG.md")
if logFile then
	for line in logFile:lines() do
		local v = line:match("^## (%d+%.%d+%.%d+)")
		if v then
			logVersion = logVersion or v
			logEntries[#logEntries + 1] = { version = v }
		elseif #logEntries > 0 and line:match("^Build: `%x%x%x%x%x%x%x+`") and line:find("/archive/%x+%.zip") then
			logEntries[#logEntries].build = true
		end
	end
	logFile:close()
end
check(logVersion == W.version, "the newest entry in CHANGELOG.md is that version: " .. tostring(logVersion))
for i = 2, #logEntries do if not logEntries[i].build then logNoBuild[#logNoBuild + 1] = logEntries[i].version end end
check(#logEntries >= 1 and #logNoBuild == 0, "every earlier version in CHANGELOG.md names its build and zip link (missing: " .. table.concat(logNoBuild, ", ") .. ")")
W.chat = {}
W.slash("version")
check(lastChat("version " .. W.version, true) ~= nil, "/df version prints it")

print("== the owner's rules")
for _, file in ipairs(tocFiles) do
	local f = io.open(ADDON .. "/" .. file)
	local text = f:read("*a")
	f:close()
	check(not text:find("TELL_MESSAGE", 1, true), file .. ": never the whisper sound (SOUNDKIT.TELL_MESSAGE)")
end

local env = { W = W, check = check, lastChat = lastChat, DF = DF, addon = ADDON }
assert(loadfile(HARNESS .. "/data_tests.lua"))(env)
assert(loadfile(HARNESS .. "/prices_tests.lua"))(env)
assert(loadfile(HARNESS .. "/value_tests.lua"))(env)
assert(loadfile(HARNESS .. "/scan_tests.lua"))(env)
assert(loadfile(HARNESS .. "/buy_tests.lua"))(env)
assert(loadfile(HARNESS .. "/ignore_tests.lua"))(env)
assert(loadfile(HARNESS .. "/menu_tests.lua"))(env)
assert(loadfile(HARNESS .. "/session_tests.lua"))(env)
assert(loadfile(HARNESS .. "/ui_tests.lua"))(env)

print(failures == 0 and "\nALL TESTS PASSED" or ("\n" .. failures .. " FAILURE(S)"))
-- run by the lua5.1 program: the exit code says it; run through lupa: the value returned does
if arg and arg[0] and arg[0]:match("run_tests%.lua$") then os.exit(failures > 0 and 1 or 0) end
return failures > 0 and failures or nil
