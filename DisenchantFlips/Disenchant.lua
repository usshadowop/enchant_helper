--[[
	Disenchant Flips  -  one press, one disenchant; what each disenchant gave (loaded after Buy.lua; see the .toc)

	0.9.0, the owner's ask: "we'll queue everything up to disenchant in a disenchant window ... Also let's keep track of
	what is generated from what items so we can make our own % tables based on what we get after say 25 destructions
	of one item."

	The queue (De.queue): what the addon bought in a session (DisenchantFlipsDB.bought, entries with a session number),
	not yet disenchanted, to be disenchanted (not the ones a vendor pays more for), not ignored, found in the bags (bags
	0 to NUM_BAG_SLOTS, never a bound item: gear you wore is bound). Oldest first. What was bought comes by mail, so an
	item still in the mailbox is counted as "not in your bags".

	The game lets no addon cast a spell by itself, so one press of a secure button disenchants one item: the button
	DisenchantFlipsDisenchantButton (SecureActionButtonTemplate, type spell, with the attributes target-bag and
	target-slot) casts Disenchant on the first item of the queue, set in its PreClick (attributes cannot change in combat:
	then it does nothing). The template puts the spell on the item only when the spell is waiting for an item
	(SpellCanTargetItem, Forever's SecureTemplates.lua): unlike a macro's /use, it never equips anything. Its key: /df dekey <key> (SetBindingClick). It sits in the Sessions & disenchant window.

	The log: when the cast succeeds (UNIT_SPELLCAST_SUCCEEDED, matched by its cast GUID from UNIT_SPELLCAST_START), the
	item's purchase is marked disenchanted (entry.de = time()) and the loot lines that follow within De.WAIT seconds
	("You receive loot: [Strange Dust]x2.", the client's LOOT_ITEM_* patterns) are its materials (entry.mats). They go
	to its session (Session.lua) and to DisenchantFlipsDB.detable[itemID] = { n, mats = { [matID] = { n (times it
	came), c (how many in all) } }, name, link, quality, minLevel, itemLevel, class }. Once an item has `ownRates`
	disenchants (0: never, to start with), its own results replace the guide table in its value (Value.lua).

	0.10.0, from the owner's first session in the game: seven disenchants, no materials read. With auto loot the
	loot window opens and closes at once, and 0.9.0 stopped listening at LOOT_CLOSED; the lines most likely come just
	after. The reading now goes on 2 s past it. And a second way: the materials' counts in the bags at the press
	(De.matCounts) against after (BAG_UPDATE_DELAYED), used when no loot line reads. Lines that did not read are shown.
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local Print = Core.Print
local D, V, I = DF.Data, DF.Value, DF.Ignore

local De = {}
DF.Disenchant = De

De.SPELL = 13262  -- Disenchant
De.WAIT = 10      -- seconds after a disenchant for its loot lines
De.AIM = 15       -- seconds a press's aim waits for its cast to succeed
De.START = 1.5    -- seconds a press's cast has to start in (else the aim is dropped: the cast never began)
De.LOOTING = 60   -- seconds a loot window opened by a disenchant may stay open
De.BUTTON = "DisenchantFlipsDisenchantButton"

function De.spellName()
	local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(De.SPELL)
	if type(name) ~= "string" or name == "" then name = GetSpellInfo and GetSpellInfo(De.SPELL) end
	return (type(name) == "string" and name ~= "") and name or "Disenchant"
end
local function IsDisenchant(spellID)
	if spellID == De.SPELL then return true end
	local name = C_Spell and C_Spell.GetSpellName and type(spellID) == "number" and C_Spell.GetSpellName(spellID)
	return name ~= nil and name == De.spellName()
end

-- does the character know Disenchant? nil: cannot tell
function De.known()
	if C_SpellBook and C_SpellBook.ContainsAnyDisenchantSpell then
		local ok, yes = pcall(C_SpellBook.ContainsAnyDisenchantSpell)
		if ok then return yes and true or false end
	end
	return nil
end

-- what may go in the queue
local function Wanted(e)
	return e.session ~= nil and not e.de and e.best ~= "vendor" and not I.has(e.itemID) and not D.NO_DE_ITEMS[e.itemID]
end

-- the queue: { { entry, bag, slot } ... }, oldest purchase first; and how many such purchases are not in the bags
function De.queue()
	local bought = Core.db().bought or {}
	local slots = {}
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local id = C_Container.GetContainerItemID(bag, slot)
			if id then
				local info = C_Container.GetContainerItemInfo(bag, slot)
				if info and not info.isBound and not info.isLocked then
					slots[id] = slots[id] or {}
					table.insert(slots[id], { bag = bag, slot = slot })
				end
			end
		end
	end
	local out, missing = {}, 0
	for _, e in ipairs(bought) do
		if Wanted(e) then
			local free = slots[e.itemID]
			if free and #free > 0 then
				local at = table.remove(free, 1)
				out[#out + 1] = { entry = e, bag = at.bag, slot = at.slot }
			else
				missing = missing + 1
			end
		end
	end
	return out, missing
end

-- the press -------------------------------------------------------------------------------
local aim      -- the item a press is disenchanting: { entry, bag, slot, at, guid }
local Bags     -- (below)
local reading  -- the disenchant whose loot lines are being read: { entry, at, got, last, before, bag, closedAt, odd }
De.state = function() return aim, reading end

local button = CreateFrame("Button", De.BUTTON, UIParent, "SecureActionButtonTemplate, UIPanelButtonTemplate")
button:SetSize(170, 26)
button:SetText("Disenchant next")
button:RegisterForClicks("AnyUp", "AnyDown") -- (the secure template acts on one of them, as the game's own key setting says)
-- (aimed: type spell, the spell, the bag and slot; not aimed: no type, so a press does nothing)
local function Clear()
	button:SetAttribute("type", nil)
	button:SetAttribute("spell", nil)
	button:SetAttribute("target-bag", nil)
	button:SetAttribute("target-slot", nil)
end
local function Aim(bag, slot)
	button:SetAttribute("type", "spell")
	button:SetAttribute("spell", De.spellName())
	button:SetAttribute("target-bag", bag)
	button:SetAttribute("target-slot", slot)
end
De.clear = Clear
Clear()
button:Hide()
De.button = button

local saidAt = -100
local function Say(fmt, ...)
	if GetTime() - saidAt < 2 then return end
	saidAt = GetTime()
	Print(fmt, ...)
end

-- how many of each material the bags hold now (0.10.0: the second way a disenchant's materials are read)
function De.matCounts()
	local out = {}
	local count = C_Item and C_Item.GetItemCount or GetItemCount
	if not count then return out end
	for id in pairs(D.MATS) do
		local ok, n = pcall(count, id)
		out[id] = (ok and type(n) == "number" and not Core.IsSecret(n)) and n or 0
	end
	return out
end

-- does a bag slot still hold what was aimed at? (bags sorted, the item moved or equipped meanwhile: no)
local function StillThere(t)
	if C_Container.GetContainerItemID(t.bag, t.slot) ~= t.entry.itemID then return false end
	local info = C_Container.GetContainerItemInfo(t.bag, t.slot)
	return info ~= nil and not info.isBound and not info.isLocked
end

-- before the secure click runs: point the button at the first item of the queue
button:SetScript("PreClick", function(self)
	if InCombatLockdown() then Say("Nothing disenchanted: not in combat.") return end
	-- (a press while a cast runs: nothing more)
	if UnitCastingInfo and UnitCastingInfo("player") then Clear() return end
	if De.known() == false then Clear(); Say("Nothing disenchanted: this character does not know Disenchant.") return end
	-- (a key press is a down and an up: while the first one's cast is on its way, the aim stays as it is, as long as
	--  the item is still in that slot; a cast that never started is let go of)
	if aim and not aim.done and not aim.guid and GetTime() - aim.at > De.START then aim = nil end
	if aim and not aim.done and GetTime() - aim.at < De.AIM and StillThere(aim) then
		Aim(aim.bag, aim.slot)
		return
	end
	aim = nil
	local q, missing = De.queue()
	local t = q[1]
	if not t then
		Clear()
		Say("Nothing to disenchant%s.", missing > 0 and " in your bags (take what you bought out of the mailbox)" or "")
		return
	end
	Aim(t.bag, t.slot)
	aim = { entry = t.entry, bag = t.bag, slot = t.slot, at = GetTime(), before = De.matCounts() }
end)

-- the log ----------------------------------------------------------------------------------
-- the client's loot lines as patterns: "You receive loot: %sx%d." -> "You receive loot: (.+)x(%d+)%."
local function Pattern(fmt)
	if type(fmt) ~= "string" then return nil end
	fmt = fmt:gsub("%%%d%$([sd])", "%%%1") -- (a numbered "%1$s", as some languages write it: the plain form)
	fmt = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
	fmt = fmt:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
	return fmt
end
local multi, single
local function Patterns()
	if multi then return end
	multi, single = {}, {}
	for _, k in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE" }) do
		multi[#multi + 1] = Pattern(_G[k])
	end
	for _, k in ipairs({ "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF" }) do
		single[#single + 1] = Pattern(_G[k])
	end
	-- (English copies, in case a global is missing)
	multi[#multi + 1] = "You receive loot: (.+)x(%d+)%."
	single[#single + 1] = "You receive loot: (.+)%."
end
-- the item and count a loot line of your own names; nil for anyone else's
function De.parseLoot(msg)
	if type(msg) ~= "string" or Core.IsSecret(msg) then return nil end
	Patterns()
	for _, p in ipairs(multi) do
		local ok, item, n = pcall(string.match, msg, p)
		if not ok then item = nil end
		if item then return tonumber(item:match("|Hitem:(%d+)")), tonumber(n) or 1 end
	end
	for _, p in ipairs(single) do
		local ok, item = pcall(string.match, msg, p)
		if not ok then item = nil end
		if item then return tonumber(item:match("|Hitem:(%d+)")), 1 end
	end
	return nil
end

-- the measured table of one item
local function Learn(e)
	local t = Core.db().detable
	local row = t[e.itemID]
	if not row then
		local info = V.item(e.itemID) or {}
		row = { n = 0, mats = {}, name = info.name or e.name, link = info.link or e.link, quality = info.quality or e.quality,
			minLevel = info.minLevel, itemLevel = info.itemLevel, class = info.kind }
		t[e.itemID] = row
	end
	row.n = row.n + 1
	for id, c in pairs(e.mats or {}) do
		local m = row.mats[id] or { n = 0, c = 0 }
		m.n, m.c = m.n + 1, m.c + c
		row.mats[id] = m
	end
end

-- what the bags gained of each material since the press (nothing lost counts)
Bags = function(r)
	if not r.before then return nil end
	local now, gained, any = De.matCounts(), {}, false
	for id, c in pairs(now) do
		local d = c - (r.before[id] or 0)
		if d > 0 then gained[id], any = d, true end
	end
	local changed = false
	for id, c in pairs(gained) do if (r.bag or {})[id] ~= c then changed = true end end
	r.bag = gained
	return any, changed
end

-- the loot lines of a disenchant are all in (or never came): it counts
local function Finish()
	local r = reading
	if not r then return end
	reading = nil
	local e = r.entry
	-- (the chat lines when they came; otherwise what the bags gained since the press)
	if not r.got then
		Bags(r)
		for id, c in pairs(r.bag or {}) do e.mats[id] = c end
		r.got = next(e.mats) ~= nil
		r.byBags = r.got
	end
	e.deUnread = (not r.got) or nil
	DF.Session.addDisenchant(e, e.mats)
	if r.got then Learn(e) end
	local parts = {}
	for id, c in pairs(e.mats or {}) do parts[#parts + 1] = ("%s x%d"):format(D.MATS[id] or tostring(id), c) end
	table.sort(parts)
	Print("Disenchanted %s: %s%s.", e.link or e.name or ("item " .. tostring(e.itemID)),
		#parts > 0 and table.concat(parts, ", ") or "no materials seen in chat or in your bags",
		r.byBags and " (read from your bags)" or "")
	if not r.got then
		for i, line in ipairs(r.odd or {}) do
			if i > 3 then break end
			Print("  A loot line that did not read: %s", line)
		end
		Print("  /df addmats %d <count> <material> adds what it gave to its session by hand.", e.session or 0)
	end
	if DF.DisenchantWindow then DF.DisenchantWindow.refresh() end
end
De.finish = Finish

Core.on("UNIT_SPELLCAST_START", function(unit, guid, spellID)
	if unit == "player" and aim and not aim.guid and GetTime() - aim.at <= De.START and IsDisenchant(spellID) then aim.guid = guid end
end)
local function Stopped(unit, guid)
	if unit == "player" and aim and not aim.done and aim.guid and aim.guid == guid then aim = nil end
end
Core.on("UNIT_SPELLCAST_FAILED", Stopped)
Core.on("UNIT_SPELLCAST_INTERRUPTED", Stopped)
Core.on("UNIT_SPELLCAST_SUCCEEDED", function(unit, guid, spellID)
	if unit ~= "player" or not IsDisenchant(spellID) then return end
	-- (only the cast our press started: its GUID, from UNIT_SPELLCAST_START; a Disenchant cast by hand is not counted)
	if not aim or aim.done or GetTime() - aim.at > De.AIM or not aim.guid or aim.guid ~= guid then return end
	local before = aim.before or De.matCounts()
	if reading then
		-- (the last disenchant's materials are in the bags by now, and this one's not yet: they are not this one's)
		Finish()
		for id, c in pairs(De.matCounts()) do if c > (before[id] or 0) then before[id] = c end end
	end
	aim.done = true
	local e = aim.entry
	aim = nil
	e.de, e.mats = time(), {}
	reading = { entry = e, at = GetTime(), got = false, before = before }
	-- (the aim has done its work: a stray press must not use that bag slot again)
	if not InCombatLockdown() then Clear() end
	if DF.DisenchantWindow then DF.DisenchantWindow.refresh() end
end)
-- (going into combat: attributes may still change in this event, not after it; the aim is emptied)
Core.on("PLAYER_REGEN_DISABLED", function() Clear() end)
-- (auto loot off: the disenchant opens a loot window, and its lines come as the window is emptied)
Core.on("LOOT_OPENED", function() if reading then reading.looting = true end end)
-- (0.10.0: the loot lines can come just after the window closes, so the reading goes on 2 s past it)
Core.on("LOOT_CLOSED", function()
	if reading and reading.looting then reading.looting, reading.closedAt = false, GetTime() end
end)
local function Open(r, now)
	return r.looting or now - r.at <= De.WAIT or (r.closedAt and now - r.closedAt <= 3)
end
Core.on("CHAT_MSG_LOOT", function(msg)
	local r = reading
	if not r or not Open(r, GetTime()) then return end
	local id, n = De.parseLoot(msg)
	if not id then
		if type(msg) == "string" and not Core.IsSecret(msg) and msg:find("|Hitem:") then
			r.odd = r.odd or {}
			if #r.odd < 3 then r.odd[#r.odd + 1] = msg:gsub("|", "||") end
		end
		return
	end
	if not D.MATS[id] then return end
	r.entry.mats[id] = (r.entry.mats[id] or 0) + n
	r.got, r.last = true, GetTime()
end)
-- (the bags gaining a material keep the reading going too)
Core.on("BAG_UPDATE_DELAYED", function()
	local r = reading
	if not r or r.got or not Open(r, GetTime()) then return end
	local any, changed = Bags(r)
	if any and changed then r.last = GetTime() end
end)
-- (all in: 2 s after the last line, bag change or closed loot window, or De.WAIT after the cast)
local ticker = CreateFrame("Frame")
ticker:SetScript("OnUpdate", function()
	local r = reading
	if not r then return end
	local now = GetTime()
	if r.looting then
		if now - r.at > De.LOOTING then Finish() end
		return
	end
	local quiet = math.max(r.last or 0, r.closedAt or 0)
	if quiet > 0 then
		if now - quiet > 2 then Finish() end
	elseif now - r.at > De.WAIT then
		Finish()
	end
end)

-- own drop rates ----------------------------------------------------------------------------
-- an item's own results as outcomes for Value (chance, count), once it has `least` disenchants; nil otherwise
function De.outcomes(itemID, least)
	local row = Core.db().detable and Core.db().detable[itemID]
	if not row or row.n < (least or 1) or row.n <= 0 then return nil end
	local out = {}
	for id, m in pairs(row.mats) do
		out[#out + 1] = { itemID = id, chance = m.n / row.n, count = m.c / m.n }
	end
	table.sort(out, function(a, b) return a.itemID < b.itemID end)
	return out, row.n
end

-- the lines /df detable shows for one item: its own results beside the guide table
function De.tableLines(itemID)
	local row = Core.db().detable[itemID]
	if not row then return nil end
	local out = { ("%s: %d disenchant%s measured."):format(row.link or row.name or ("item " .. itemID), row.n, row.n == 1 and "" or "s") }
	local guide = {}
	local info = V.item(itemID)
	if info and V.disenchantable(info) then
		local r = D.rowFor(info.minLevel, info.itemLevel)
		for _, o in ipairs(D.outcomes(r, info.quality, info.kind, info.itemLevel) or {}) do guide[o.itemID] = o end
	end
	local ids = {}
	for id in pairs(row.mats) do ids[#ids + 1] = id end
	for id in pairs(guide) do if not row.mats[id] then ids[#ids + 1] = id end end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local m, g = row.mats[id], guide[id]
		out[#out + 1] = ("  %s: yours %s%s; guide %s"):format(D.MATS[id] or tostring(id),
			m and V.pct(m.n / row.n) or "0%", m and (" x" .. ("%.1f"):format(m.c / m.n)) or "",
			g and (V.pct(g.chance) .. " x" .. tostring(g.count)) or "none")
	end
	return out
end

-- /df de: the Sessions & disenchant window (DisenchantWindow.lua)
-- /df dekey <key> | none: the key that disenchants the next item
Core.command("dekey", function(rest)
	local key = (rest or ""):upper():gsub("%s+", "")
	local function Current() return GetBindingKey and GetBindingKey("CLICK " .. De.BUTTON .. ":LeftButton") end
	if key == "" then
		Print("The disenchant key: %s.", Current() or "none. /df dekey F9 binds one")
	elseif InCombatLockdown() then
		Print("Key bindings cannot change in combat.")
	elseif key == "NONE" or key == "OFF" then
		local k = Current()
		while k do
			SetBinding(k)
			k = Current()
		end
		SaveBindings(GetCurrentBindingSet())
		Print("The disenchant key: none.")
	elseif SetBindingClick and SetBindingClick(key, De.BUTTON) then
		SaveBindings(GetCurrentBindingSet())
		Print("The disenchant key: %s. Each press disenchants the next item of the queue (/df de).", key)
	else
		Print("Could not bind '%s'.", key)
	end
	if DF.DisenchantWindow then DF.DisenchantWindow.refresh() end
end, "/df dekey <key>: the key that disenchants the next item bought (/df dekey none unbinds it)")
function De.keyText() return GetBindingKey and GetBindingKey("CLICK " .. De.BUTTON .. ":LeftButton") end

-- /df detable [<item>]
Core.command("detable", function(rest)
	local t = Core.db().detable
	rest = rest or ""
	if rest ~= "" then
		local id = I.idOf(rest)
		local lines = id and De.tableLines(id)
		if not lines then Print("No disenchants of %s measured yet.", rest) return end
		for _, line in ipairs(lines) do Print("%s", line) end
		return
	end
	local list = {}
	for id, row in pairs(t) do list[#list + 1] = { id = id, row = row } end
	table.sort(list, function(a, b) if a.row.n ~= b.row.n then return a.row.n > b.row.n end return a.id < b.id end)
	local least = Core.get("ownRates") or 0
	Print("Your own disenchant results: %d item(s). %s", #list,
		least > 0 and ("An item's own results replace the guide table once it has " .. least .. " disenchants.") or "The guide table is used for values (Options: Use my own drop rates after).")
	for i = 1, math.min(10, #list) do
		local e = list[i]
		Print("  %s: %d", e.row.link or e.row.name or ("item " .. e.id), e.row.n)
	end
	if #list > 0 then Print("  /df detable <item>: one item's rates beside the guide table.") end
end, "/df detable [item]: what your disenchants gave, per item, beside the guide table")
