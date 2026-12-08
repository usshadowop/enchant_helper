--[[
	Disenchant Flips  -  numbered sessions, and what each one made (loaded after Scan.lua, before Buy.lua)

	0.9.0, the owner's ask: "I want to see what session I'm currently on, give them number values. Then I'll buy until
	either the session is tapped out at my max limit or there should be an end session button. From that we'll queue
	everything up to disenchant ... Then we'll take the mats that created and make a potential value output from current
	market prices. Then as we sell, actual value output or profit calculation."

	A session is open from its start until it is tapped out (what the session limit, capSession, has left is under
	Se.TAPPED of it) or ended with the End session button (/df session end). Between sessions nothing is bought; the
	next starts with Start session (the window, the Buy button's click, /df session start). The first opens by itself.
	Kept in DisenchantFlipsDB.sessions[n] = { n, start, stop, why ("limit" / "button"), spent, count, profit (expected,
	at buying), de (disenchanted), mats = { [matID] = count made }, sold = { [matID] = { count, money } } }, and
	DisenchantFlipsDB.sessionOpen = n of the open one (nil: none). Each purchase (DisenchantFlipsDB.bought) carries its
	session's number.

	Sales: the mail an auction sale brings (its invoice names the material and the count) is counted when its gold
	reaches the bags (the hooks on TakeInboxMoney and AutoLootMailItem, then PLAYER_MONEY: a take the game refuses
	counts nothing). The game does not say which session a sold dust came from, so a sale goes to the sessions that made
	that material, oldest first (the owner agreed: "safe assumptions"). What the sessions did not make (bought, farmed)
	is not counted. Kept in DisenchantFlipsDB.sales (the last Se.KEEP_SALES).

	0.10.0, the owner's ask: "Can we read their sold entries from the auctions menu since even though I don't have them in
	my inv yet they are sold and will be coming." Sold, gold on its way: the auction house's own Auctions tab keeps a
	sold auction for about an hour ("Sold: ... Incoming Amount") before it mails the gold. Whenever that list is read
	(OWNED_AUCTIONS_UPDATED: the game's own Auctions tab asks for it), its sold rows of materials are kept in
	DisenchantFlipsDB.pending[auctionID] = { t, mat, count, money (the row's buyoutAmount, what the tab shows as the
	incoming amount) }. They go to sessions the way sales do (oldest first, within what each made and has not sold) and
	count in the potential profit, not in the profit. When the sale's mail gold is taken, Se.sale uses them up (oldest
	first, by material and count), so nothing counts twice; a used-up row is kept (count 0) until it is Se.PENDING_DAYS
	old, so a second read of the list does not bring it back.

	Materials added by hand (0.10.0): /df addmats <session> <count> <material>, or /df addmats <session> auctions (all
	the materials of your auctions as last read, listed and sold): for disenchants whose materials were not read. Sales
	counted before that, that no session had made, are then given to it (Rematch).
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local Print = Core.Print
local D, P, H = DF.Data, DF.Prices, DF.House

local Se = {}
DF.Session = Se

Se.TAPPED = 0.05     -- a session whose limit has less than this share left is tapped out, and ends
Se.KEEP_SALES = 500  -- sales remembered
Se.WAIT = 10         -- seconds a taken sale mail waits for its gold to arrive
Se.PENDING_DAYS = 31 -- days a sold auction waiting for its gold is kept (a mail lasts 30)

local function db() return Core.db() end
local function IsNum(x) return type(x) == "number" and not Core.IsSecret(x) end
local function Pending()
	local p = db().pending
	if type(p) ~= "table" then p = {}; db().pending = p end
	return p
end
-- the pending rows of a material (or all), oldest first, with something left
local function PendingList(mat)
	local list = {}
	for key, x in pairs(Pending()) do
		if (x.count or 0) > 0 and (not mat or x.mat == mat) then list[#list + 1] = { key = key, x = x } end
	end
	table.sort(list, function(a, b) if (a.x.t or 0) ~= (b.x.t or 0) then return (a.x.t or 0) < (b.x.t or 0) end return a.key < b.key end)
	return list
end
function Se.list()
	local d = db()
	if type(d.sessions) ~= "table" then d.sessions = {} end
	return d.sessions
end
function Se.get(n) return n and Se.list()[n] end
function Se.current()
	local d = db()
	return d and d.sessionOpen and Se.list()[d.sessionOpen] or nil
end
function Se.last() local l = Se.list() return l[#l] end
function Se.nextNumber() return #Se.list() + 1 end

-- the buying side's running figures (Buy.state) follow the open session
local function Sync()
	local B = DF.Buy
	if not B then return end
	local s = Se.current()
	B.state.spent, B.state.count, B.state.profit = s and s.spent or 0, s and s.count or 0, s and s.profit or 0
end
Se.sync = Sync

local function Changed()
	if DF.Window then DF.Window.refresh() end
	if DF.DisenchantWindow then DF.DisenchantWindow.refresh() end
end

-- start the next session (nothing when one is open); the open session
function Se.start(quiet)
	local cur = Se.current()
	if cur then return cur end
	local list = Se.list()
	local s = { n = #list + 1, start = time(), spent = 0, count = 0, profit = 0, de = 0, mats = {}, sold = {} }
	list[s.n] = s
	db().sessionOpen = s.n
	Sync()
	if not quiet then Print("Session %d started.", s.n) end
	Changed()
	return s
end

-- end the open session: why is "limit" (tapped out) or "button"
function Se.finish(why)
	local s = Se.current()
	if not s then return nil end
	s.stop, s.why = time(), why or "button"
	db().sessionOpen = nil
	Sync()
	Print("Session %d %s: %d bought for %s, %s expected profit. Open Sessions & disenchant (/df de) to disenchant them; Start session %d when you want to buy again.",
		s.n, s.why == "limit" and "is tapped out" or "ended", s.count, Core.money(s.spent), Core.money(s.profit), s.n + 1)
	Changed()
	return s
end

-- a purchase went through (Buy.lua): count it to its session; a session that is tapped out ends
function Se.addPurchase(entry)
	local s = Se.get(entry.session) or Se.current()
	if not s then return end
	entry.session = s.n
	s.spent, s.count, s.profit = (s.spent or 0) + (entry.paid or 0), (s.count or 0) + 1, (s.profit or 0) + ((entry.worth or 0) - (entry.paid or 0))
	if s.n == db().sessionOpen then
		local cap = DF.Buy.capSession()
		if cap and cap - s.spent < cap * Se.TAPPED then Se.finish("limit") end
	end
end

-- a disenchant finished (Disenchant.lua): the materials it gave, to its session
function Se.addDisenchant(entry, mats)
	local s = Se.get(entry.session)
	if not s then return end
	s.de = (s.de or 0) + 1
	s.mats = s.mats or {}
	for id, c in pairs(mats or {}) do s.mats[id] = (s.mats[id] or 0) + c end
	Changed()
end

-- the purchases of a session
function Se.items(n)
	local out = {}
	for _, e in ipairs(db().bought or {}) do
		if e.session == n then out[#out + 1] = e end
	end
	return out
end

-- sales ---------------------------------------------------------------------------------------
local matByName
local function MatOf(name)
	if not matByName then
		matByName = {}
		for id, n in pairs(D.MATS) do matByName[n:lower()] = id end
	end
	if type(name) ~= "string" then return nil end
	return matByName[name:lower()] or matByName[(name:gsub("%s*%(%d+%)%s*$", "")):lower()]
end
Se.matOf = MatOf

-- a sale of a material: its gold, to the sessions that made it, oldest first. What is left over was not theirs.
function Se.sale(matID, count, money)
	count = math.max(1, math.floor(tonumber(count) or 1))
	money = tonumber(money) or 0
	-- (its sold auction, read earlier from the Auctions tab, is no longer on its way)
	local use = count
	for _, p in ipairs(PendingList(matID)) do
		if use <= 0 then break end
		local x = p.x
		local take = math.min(x.count, use)
		x.money = math.floor((x.money or 0) * (x.count - take) / x.count + 0.5)
		x.count, use = x.count - take, use - take
		if x.count <= 0 then x.got = time() end
	end
	local each, left, given = money / count, count, {}
	for _, s in ipairs(Se.list()) do
		if left <= 0 then break end
		local made = s.mats and s.mats[matID] or 0
		s.sold = s.sold or {}
		local sold = s.sold[matID] or { count = 0, money = 0 }
		local room = made - sold.count
		if room > 0 then
			local take = math.min(room, left)
			sold.count, sold.money = sold.count + take, sold.money + each * take
			s.sold[matID] = sold
			given[s.n] = take
			left = left - take
		end
	end
	local sales = db().sales or {}
	db().sales = sales
	sales[#sales + 1] = { t = time(), mat = matID, count = count, money = money, given = given, other = left }
	while #sales > Se.KEEP_SALES do table.remove(sales, 1) end
	Changed()
	return given, left
end

-- a sale mail taken: waits for its gold
local waiting, lastMoney = {}, nil
local function MailTaken(i)
	if type(i) ~= "number" then return end
	local kind, itemName, _, _, _, _, _, _, _, _, count = GetInboxInvoiceInfo(i)
	if kind ~= "seller" then return end
	local mat = MatOf(itemName)
	if not mat then return end
	local _, _, _, subject, money = GetInboxHeaderInfo(i)
	money = tonumber(money) or 0
	if money <= 0 then return end
	local now = GetTime()
	for _, w in ipairs(waiting) do
		if w.index == i and w.money == money and w.subject == subject and now - w.at < Se.WAIT then return end -- (a second click)
	end
	if not lastMoney then lastMoney = GetMoney() end
	waiting[#waiting + 1] = { index = i, subject = subject, mat = mat, count = tonumber(count), money = money, at = now }
end
Se.mailTaken = MailTaken
if hooksecurefunc then
	if TakeInboxMoney then hooksecurefunc("TakeInboxMoney", MailTaken) end
	if AutoLootMailItem then hooksecurefunc("AutoLootMailItem", MailTaken) end
end
Core.on("MAIL_SHOW", function() lastMoney = GetMoney() end)
Core.on("PLAYER_MONEY", function()
	local money = GetMoney()
	if type(money) ~= "number" or Core.IsSecret(money) then return end
	local gained = money - (lastMoney or money)
	lastMoney = money
	local now = GetTime()
	local keep = {}
	-- (only a sale whose mail has given up its gold: another gold coming in must not stand in for it)
	local function Taken(w)
		local _, _, _, subject, left = GetInboxHeaderInfo(w.index)
		return subject ~= w.subject or (tonumber(left) or 0) < w.money
	end
	for _, w in ipairs(waiting) do
		-- (0.10.0: one that waited too long is dropped first: its mail's place may hold another mail by now)
		if now - w.at > Se.WAIT then
			-- (dropped)
		elseif gained >= w.money and Taken(w) then
			gained = gained - w.money
			Se.sale(w.mat, w.count, w.money)
		else
			keep[#keep + 1] = w
		end
	end
	waiting = keep
end)

-- sold, gold on its way -------------------------------------------------------------------------
Se.SOLD = (Enum and Enum.AuctionStatus and Enum.AuctionStatus.Sold) or 1
local owned  -- your auctions of materials as last read: [matID] = { listed, sold }
function Se.owned() return owned end
function Se.readOwned()
	local AH = C_AuctionHouse
	if not AH or not AH.GetNumOwnedAuctions or not AH.GetOwnedAuctionInfo then return nil end
	local ok, num = pcall(AH.GetNumOwnedAuctions)
	if not ok or not IsNum(num) then return nil end
	local p, now, found = Pending(), time(), 0
	owned = {}
	for i = 1, num do
		local ok2, a = pcall(AH.GetOwnedAuctionInfo, i)
		local id = ok2 and type(a) == "table" and type(a.itemKey) == "table" and a.itemKey.itemID
		if IsNum(id) and D.MATS[id] and IsNum(a.quantity) and a.quantity > 0 then
			local o = owned[id] or { listed = 0, sold = 0 }
			owned[id] = o
			if a.status == Se.SOLD then
				o.sold = o.sold + a.quantity
				local key = IsNum(a.auctionID) and tostring(a.auctionID)
				if key and not p[key] then
					local money = IsNum(a.buyoutAmount) and a.buyoutAmount or (IsNum(a.bidAmount) and a.bidAmount) or 0
					p[key] = { t = now, mat = id, count = a.quantity, money = money }
					found = found + 1
				end
			else
				o.listed = o.listed + a.quantity
			end
		end
	end
	for key, x in pairs(p) do
		if now - (x.t or 0) > Se.PENDING_DAYS * 86400 then p[key] = nil end
	end
	Changed()
	return found
end
Core.on("OWNED_AUCTIONS_UPDATED", function() Se.readOwned() end)

-- the pending sales as the sessions' shares: [n] = { count, money, mats = { [matID] = count } }; what no session
-- made is in out.other
function Se.pendingShares()
	local room, out = {}, { other = { count = 0, money = 0, mats = {} } }
	for _, s in ipairs(Se.list()) do
		room[s.n] = {}
		for id, c in pairs(s.mats or {}) do
			local sold = s.sold and s.sold[id]
			room[s.n][id] = c - (sold and sold.count or 0)
		end
	end
	for _, p in ipairs(PendingList()) do
		local x = p.x
		local left, each = x.count, (x.money or 0) / x.count
		for _, s in ipairs(Se.list()) do
			if left <= 0 then break end
			local r = room[s.n][x.mat] or 0
			if r > 0 then
				local take = math.min(r, left)
				room[s.n][x.mat] = r - take
				local o = out[s.n] or { count = 0, money = 0, mats = {} }
				out[s.n] = o
				o.count, o.money = o.count + take, o.money + each * take
				o.mats[x.mat] = (o.mats[x.mat] or 0) + take
				left = left - take
			end
		end
		if left > 0 then
			local o = out.other
			o.count, o.money = o.count + left, o.money + each * left
			o.mats[x.mat] = (o.mats[x.mat] or 0) + left
		end
	end
	return out
end

-- sales counted before a session had the materials (no session made them): given to it now, oldest first
local function Rematch(s)
	for _, x in ipairs(db().sales or {}) do
		local left = x.other or 0
		if left > 0 and (x.t or 0) >= (s.start or 0) then
			local made = s.mats and s.mats[x.mat] or 0
			s.sold = s.sold or {}
			local sold = s.sold[x.mat] or { count = 0, money = 0 }
			local room = made - sold.count
			if room > 0 then
				local take = math.min(room, left)
				sold.count, sold.money = sold.count + take, sold.money + (x.money / x.count) * take
				s.sold[x.mat] = sold
				x.given = x.given or {}
				x.given[s.n] = (x.given[s.n] or 0) + take
				x.other = left - take
			end
		end
	end
end
-- materials a session made, added by hand (count may be negative, to take some off)
function Se.addMats(n, matID, count)
	local s = Se.get(n)
	if not s or not D.MATS[matID] or not IsNum(count) then return nil end
	s.mats = s.mats or {}
	local sold = s.sold and s.sold[matID]
	local now = math.max(sold and sold.count or 0, (s.mats[matID] or 0) + count)
	s.added = s.added or {}
	s.added[matID] = (s.added[matID] or 0) + (now - (s.mats[matID] or 0))
	s.mats[matID] = now > 0 and now or nil
	Rematch(s)
	Changed()
	return now
end

-- the figures -------------------------------------------------------------------------------
-- a session's money, as it stands: { bought, spent, expected, de, toDe, toVendor, inBags, mats (count made), unsold,
-- matsValue (the unsold materials at today's prices, after the cut; nil parts: no price), unpriced, soldCount,
-- soldMoney, leftWorth (what its items not yet disenchanted were worth when bought), potential, profit }
function Se.figures(n)
	local s = Se.get(n)
	if not s then return nil end
	local f = { n = s.n, bought = s.count or 0, spent = s.spent or 0, expected = s.profit or 0, de = s.de or 0, toDe = 0, toVendor = 0,
		made = 0, unsold = 0, matsValue = 0, unpriced = 0, soldCount = 0, soldMoney = 0, leftWorth = 0 }
	for _, e in ipairs(Se.items(s.n)) do
		if not e.de then
			if e.best == "vendor" then f.toVendor = f.toVendor + 1 else f.toDe = f.toDe + 1 end
			f.leftWorth = f.leftWorth + (e.worth or 0)
		end
	end
	local keep = 1 - H.cut() / 100
	local pend = Se.pendingShares()[s.n] or { count = 0, money = 0, mats = {} }
	f.pendingCount, f.pendingMoney = pend.count, math.floor(pend.money + 0.5)
	for _, e in ipairs(Se.items(s.n)) do
		if e.de and e.deUnread then f.unread = (f.unread or 0) + 1 end
	end
	for id, c in pairs(s.mats or {}) do
		f.made = f.made + c
		local sold = s.sold and s.sold[id]
		local left = c - (sold and sold.count or 0) - (pend.mats[id] or 0)
		if left > 0 then
			f.unsold = f.unsold + left
			local price = P.price(id)
			if price then f.matsValue = f.matsValue + left * price * keep else f.unpriced = f.unpriced + left end
		end
	end
	for _, sold in pairs(s.sold or {}) do
		f.soldCount, f.soldMoney = f.soldCount + sold.count, f.soldMoney + sold.money
	end
	f.matsValue, f.soldMoney = math.floor(f.matsValue + 0.5), math.floor(f.soldMoney + 0.5)
	f.potential = f.soldMoney + f.pendingMoney + f.matsValue + f.leftWorth - f.spent
	f.profit = f.soldMoney - f.spent
	return f
end

-- the materials a session made, most first: "Strange Dust x23, Lesser Magic Essence x6"
function Se.matsText(n, most)
	local s = Se.get(n)
	local list = {}
	for id, c in pairs(s and s.mats or {}) do list[#list + 1] = { id = id, c = c } end
	table.sort(list, function(a, b) if a.c ~= b.c then return a.c > b.c end return a.id < b.id end)
	local out = {}
	for i, m in ipairs(list) do
		if most and i > most then out[#out + 1] = ("%d more"):format(#list - most) break end
		out[#out + 1] = ("%s x%d"):format(D.MATS[m.id] or ("item " .. m.id), m.c)
	end
	return #out > 0 and table.concat(out, ", ") or "none yet"
end

-- one line: "Session 4 (open): 12 bought for 31g of 40g, 9g expected profit"
function Se.headline(n)
	local s = Se.get(n)
	if not s then return "No sessions yet." end
	local cap = DF.Buy and DF.Buy.capSession()
	local state = s.n == db().sessionOpen and "open" or (s.why == "limit" and "tapped out" or "ended")
	return ("Session %d (%s): %d bought for %s%s, %s expected profit."):format(s.n, state, s.count or 0, Core.money(s.spent or 0),
		(state == "open" and cap) and (" of " .. Core.money(cap)) or "", Core.money(s.profit or 0))
end

-- the lines /df session and the window show for a session
function Se.lines(n)
	local f = Se.figures(n)
	if not f then return { "No sessions yet." } end
	local out = { Se.headline(n) }
	out[#out + 1] = ("Disenchanted %d of %d%s%s."):format(f.de, f.de + f.toDe, f.toDe > 0 and (", " .. f.toDe .. " to go") or "",
		f.toVendor > 0 and (", " .. f.toVendor .. " for a vendor") or "")
	out[#out + 1] = "Materials made: " .. Se.matsText(n, 4) .. "."
	if (f.unread or 0) > 0 then
		out[#out + 1] = ("%d disenchant%s read no materials: /df addmats %d <count> <material> adds them, or /df addmats %d auctions."):format(
			f.unread, f.unread == 1 and "" or "s", n, n)
	end
	if f.made > 0 then
		out[#out + 1] = ("Unsold materials at today's prices, after the cut: %s%s."):format(Core.money(f.matsValue),
			f.unpriced > 0 and (" (" .. f.unpriced .. " with no price)") or "")
	end
	if f.pendingCount > 0 then
		out[#out + 1] = ("Sold, gold on its way: %d for %s (your Auctions tab; it counts as profit once you take the mail's gold)."):format(
			f.pendingCount, Core.money(f.pendingMoney))
	end
	out[#out + 1] = ("Sold: %d for %s. Profit so far: %s."):format(f.soldCount, Core.money(f.soldMoney), Core.money(f.profit))
	out[#out + 1] = ("Potential profit: %s (sold%s, plus unsold materials at today's prices%s, minus spent)."):format(Core.money(f.potential),
		f.pendingCount > 0 and ", plus sold with the gold on its way" or "",
		f.leftWorth > 0 and ", plus what the items not yet disenchanted were worth" or "")
	return out
end

Core.afterLoad(function()
	if #Se.list() == 0 then Se.start(true) end
	Sync()
	local m = GetMoney and GetMoney()
	if type(m) == "number" and not Core.IsSecret(m) then lastMoney = m end
end)

-- /df session [end | start | <n>]
Core.command("session", function(rest)
	local w = (rest or ""):lower():match("^%s*(%S*)")
	if w == "end" then
		if not Se.finish("button") then Print("No session is open. /df session start opens session %d.", Se.nextNumber()) end
		return
	elseif w == "start" or w == "new" then
		if Se.current() then Print("Session %d is open already.", Se.current().n) else Se.start() end
		return
	end
	local n = tonumber(w) or (Se.current() and Se.current().n) or (Se.last() and Se.last().n)
	if not Se.get(n) then Print("No session %s. %d so far.", tostring(w ~= "" and w or ""), #Se.list()) return end
	for _, line in ipairs(Se.lines(n)) do Print("  %s", line) end
	if not Se.current() then Print("  No session is open: nothing is bought until /df session start (or Start session in the window).") end
end, "/df session [n]: how a session stands (the open one, or number n); /df session end, /df session start")

-- /df sales: the last sales counted
Core.command("sales", function()
	local sales = db().sales or {}
	local pend = PendingList()
	if #pend > 0 then
		local total, money = 0, 0
		for _, p in ipairs(pend) do total, money = total + p.x.count, money + (p.x.money or 0) end
		Print("Sold, gold on its way (from your Auctions tab): %d for %s. They count as sales when you take the mail's gold.", total, Core.money(money))
	else
		Print("Sold, gold on its way: none read. Open the Auctions tab at the auction house to read your sold auctions.")
	end
	Print("Material sales counted: %d.", #sales)
	for i = math.max(1, #sales - 9), #sales do
		local x = sales[i]
		local to = {}
		for n, c in pairs(x.given or {}) do to[#to + 1] = ("session %d: %d"):format(n, c) end
		table.sort(to)
		Print("  %s x%d for %s%s%s", D.MATS[x.mat] or tostring(x.mat), x.count, Core.money(x.money), #to > 0 and (" (" .. table.concat(to, ", ") .. ")") or " (no session made these)",
			(x.other or 0) > 0 and #to > 0 and (", " .. x.other .. " not from a session") or "")
	end
end, "/df sales: the last sales of materials counted to sessions")

-- /df addmats <session> <count> <material> | /df addmats <session> auctions
Core.command("addmats", function(rest)
	local n, what = (rest or ""):match("^%s*(%d+)%s+(.-)%s*$")
	n = tonumber(n)
	if not n or not Se.get(n) or what == "" then
		Print("/df addmats <session> <count> <material>, e.g. /df addmats 1 4 Soul Dust (a minus count takes some off); /df addmats <session> auctions adds your auctions' materials.")
		return
	end
	if what:lower() == "auctions" then
		if not owned then Print("Open the Auctions tab at the auction house first, so your auctions can be read.") return end
		local parts = {}
		for id, o in pairs(owned) do
			local c = o.listed + o.sold
			if c > 0 then Se.addMats(n, id, c); parts[#parts + 1] = ("%s x%d"):format(D.MATS[id], c) end
		end
		table.sort(parts)
		Print("Session %d: added %s.", n, #parts > 0 and table.concat(parts, ", ") or "nothing (no materials up for auction)")
		return
	end
	local c, name = what:match("^(%-?%d+)%s+(.+)$")
	c = tonumber(c)
	local id = name and (MatOf(name) or (DF.Ignore and DF.Ignore.idOf and DF.Ignore.idOf(name)))
	if not c or not id or not D.MATS[id] then Print("Not a material: %s. Write its name as in the game, e.g. Greater Magic Essence.", name or what) return end
	local now = Se.addMats(n, id, c)
	Print("Session %d: %s x%d made.", n, D.MATS[id], now or 0)
end, "/df addmats <session> <count> <material>: add materials a session's disenchants made by hand (or <session> auctions)")
