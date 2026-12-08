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

local function db() return Core.db() end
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
		if gained >= w.money and Taken(w) then
			gained = gained - w.money
			Se.sale(w.mat, w.count, w.money)
		elseif now - w.at < Se.WAIT then
			keep[#keep + 1] = w
		end
	end
	waiting = keep
end)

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
	for id, c in pairs(s.mats or {}) do
		f.made = f.made + c
		local sold = s.sold and s.sold[id]
		local left = c - (sold and sold.count or 0)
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
	f.potential = f.soldMoney + f.matsValue + f.leftWorth - f.spent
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
	if f.made > 0 then
		out[#out + 1] = ("Unsold materials at today's prices, after the cut: %s%s."):format(Core.money(f.matsValue),
			f.unpriced > 0 and (" (" .. f.unpriced .. " with no price)") or "")
	end
	out[#out + 1] = ("Sold: %d for %s. Profit so far: %s."):format(f.soldCount, Core.money(f.soldMoney), Core.money(f.profit))
	out[#out + 1] = ("Potential profit: %s (sold, plus unsold materials at today's prices%s, minus spent)."):format(Core.money(f.potential),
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
