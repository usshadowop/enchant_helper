-- 0.9.0: numbered sessions (Session.lua), the disenchant window and its one-press disenchants (Disenchant.lua,
-- DisenchantWindow.lua), what each disenchant gave (the item's own drop rates), sales from the mail matched to the
-- sessions oldest first, the figures, and the mouse wheel tick box on the main window.
local env = ...
local W, check, lastChat, DF = env.W, env.check, env.lastChat, env.DF
local Core, P, V, H, B, Win = DF.Core, DF.Prices, DF.Value, DF.House, DF.Buy, DF.Window
local Se, De, Dw, Ig = DF.Session, DF.Disenchant, DF.DisenchantWindow, DF.Ignore
local db = DisenchantFlipsDB

local function strip(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")) end
local function chatHas(text) for _, l in ipairs(W.chat) do if strip(l):find(text, 1, true) then return true end end return false end

local DUST, LESSER, GREATER = 10940, 10938, 10939
local GLOVES, BRACERS, DAGGER, SHIELD = 52001, 52002, 52003, 52004 -- (buy_tests.lua's items)
W.fire("AUCTION_HOUSE_CLOSED")
W.zone, W.subzone = "Orgrimmar", ""
H.reset()
for _, s in ipairs(Core.SETTINGS) do Core.set(s.key, s.default) end
db.prices, db.warm = { faction = {} }, {}
P.note(DUST, 144, 100, "faction"); P.note(LESSER, 300, 10, "faction"); P.note(GREATER, 504, 10, "faction"); P.note(10978, 454, 10, "faction")
db.sessions, db.sessionOpen, db.bought, db.detable, db.sales = {}, nil, {}, {}, {}
B.state.pending, B.state.late = nil, {}
W.chat = {}

print("== 0.9.0: numbered sessions")
local s1 = Se.start()
check(s1.n == 1 and db.sessionOpen == 1 and chatHas("Session 1 started."), "session 1 starts")
check(Se.start() == s1, "starting while one is open: the same session")
Se.finish("button")
check(Se.current() == nil and s1.why == "button" and s1.stop ~= nil and chatHas("Session 1 ended"), "End session: session 1 ended")
check(B.buttonText() == "Start session 2" and B.why({ auctionID = 1, buyout = 1, itemID = GLOVES }) ~= nil, "nothing is bought between sessions; the Buy button reads Start session 2")
Win.show()
W.run(1)
check(Win.buttons.sessions:GetText() == "Sessions & disenchant" and Win.buttons.session:GetText() == "Start session 2", "the main window: Sessions & disenchant, and Start session 2")
W.click(Win.buttons.session)
check(Se.current() and Se.current().n == 2, "its click starts session 2")
W.run(1)
check(Win.buttons.session:GetText() == "End session", "and the button now reads End session")
Core.set("capSession", 1) -- (1g: tapped out under 5s left)
Se.addPurchase({ itemID = GLOVES, paid = 9000, worth = 9500, session = 2 })
check(Se.current() and Se.current().n == 2, "1g limit, 90s spent: 10s left, still open")
Se.addPurchase({ itemID = GLOVES, paid = 600, worth = 900, session = 2 })
check(Se.current() == nil and db.sessions[2].why == "limit" and db.sessions[2].spent == 9600 and db.sessions[2].count == 2, "4s left, under 5% of the limit: session 2 is tapped out")
check(chatHas("Session 2 is tapped out: 2 bought for 96s, 8s expected profit"), "and says so, with what it bought")
Core.set("capSession", 200)
W.chat = {}
W.slash("session start")
check(Se.current().n == 3 and chatHas("Session 3 started."), "/df session start: session 3")
W.slash("session 2")
check(chatHas("Session 2 (tapped out): 2 bought for 96s") , "/df session 2: how session 2 stands")

print("== 0.9.0: the queue to disenchant")
local function Bought(id, n, extra)
	local e = { itemID = id, name = W.items[id].name, link = W.link(id), paid = 100, worth = 422, best = "disenchant", session = n, t = time() }
	for k, v in pairs(extra or {}) do e[k] = v end
	db.bought[#db.bought + 1] = e
	return e
end
local old = Bought(GLOVES, nil)                         -- (bought before 0.9.0: no session)
local e1 = Bought(GLOVES, 3)
local e2 = Bought(BRACERS, 3)
local e3 = Bought(DAGGER, 3)                            -- (still in the mail)
local e4 = Bought(SHIELD, 3, { best = "vendor" })       -- (for a vendor)
db.sessions[3].count, db.sessions[3].spent, db.sessions[3].profit = 4, 400, 1288
W.bags = { [0] = { 6948, GLOVES, BRACERS, SHIELD }, [1] = { GLOVES } }
W.bagCounts, W.bound = nil, {}
local q, missing = De.queue()
check(#q == 2 and q[1].entry == e1 and q[1].bag == 0 and q[1].slot == 2 and q[2].entry == e2 and q[2].slot == 3, "two to disenchant, oldest first: the gloves (bag 0, slot 2), the bracers")
check(missing == 1, "the dagger is not in the bags: counted as still in the mail")
W.bound[BRACERS] = true
q = De.queue()
check(#q == 1, "a bound item is never in the queue")
W.bound = {}
Ig.add(BRACERS)
check(#De.queue() == 1, "nor an ignored one")
Ig.remove(BRACERS)

print("== 0.9.0: the Sessions & disenchant window")
W.click(Win.buttons.sessions)
check(Dw.frame:IsShown(), "the main window's button opens it")
check(Dw.whichLabel:GetText() == "Session 3 of 3" and strip(Dw.linesLabel:GetText()):find("Session 3 (open): 4 bought for 4s of 200g", 1, true) ~= nil, "it shows the open session: " .. strip(Dw.linesLabel:GetText()):gsub("\n", " / "))
check(strip(Dw.queueLabel:GetText()):find("2 in your bags, oldest first. 1 more not in your bags yet: take what you bought out of the mailbox.", 1, true) ~= nil, "the queue: " .. strip(Dw.queueLabel:GetText()))
check(Dw.rows[1]:IsShown() and strip(Dw.rows[1].name:GetText()):find("Buyer's Gloves", 1, true) and Dw.rows[2]:IsShown() and not Dw.rows[3]:IsShown(), "a row for each")
check(Dw.deButton:GetText() == "Disenchant next (2 left)" and Dw.deButton:GetParent() == Dw.frame, "the button: Disenchant next (2 left)")
W.click(Dw.prevButton)
check(Dw.whichLabel:GetText() == "Session 2 of 3" and strip(Dw.linesLabel:GetText()):find("Session 2 (tapped out)", 1, true) ~= nil, "< shows session 2")
W.click(Dw.nextButton)
check(Dw.whichLabel:GetText() == "Session 3 of 3", "> back to session 3")
check(not (function() for _, n in ipairs(UISpecialFrames) do if n == "DisenchantFlipsDisenchantFrame" then return true end end end)(), "Escape does not close it (it holds a secure button)")

print("== 0.9.0: one press, one disenchant")
W.casts = {}
W.secureClick(De.button)
check(W.casts[1] == "Disenchant 0 2", "a press: the button casts Disenchant on the first item (" .. tostring(W.casts[1]) .. ")")
W.secureClick(De.button, "LeftButton")
check(W.casts[2] == W.casts[1], "the key's second half (up after down): the same item, not the next")
W.fire("UNIT_SPELLCAST_START", "player", "cast-1", 13262)
W.casting = "Disenchant"
W.secureClick(De.button)
check(W.casts[3] == "", "a press while the cast runs: nothing")
W.casting = nil
W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 13262)
table.remove(W.bags[0], 2) -- (the gloves are gone)
check(e1.de ~= nil and De.button:GetAttribute("type") == nil, "the cast went through: the gloves are disenchanted, the button emptied")
W.chat = {}
W.fire("CHAT_MSG_LOOT", "Bob receives loot: " .. W.link(DUST) .. "x5.")
W.fire("CHAT_MSG_LOOT", "You receive loot: " .. W.link(DUST) .. "x2.")
W.fire("CHAT_MSG_LOOT", "You receive loot: " .. W.link(LESSER) .. ".")
W.fire("CHAT_MSG_LOOT", "You receive loot: " .. W.link(6948) .. ".") -- (not a material)
W.run(2.5)
check(e1.mats[DUST] == 2 and e1.mats[LESSER] == 1 and e1.mats[6948] == nil, "its loot lines: 2 Strange Dust, 1 Lesser Magic Essence (another player's and a non-material left out)")
check(db.sessions[3].de == 1 and db.sessions[3].mats[DUST] == 2 and db.sessions[3].mats[LESSER] == 1, "counted to session 3")
local t = db.detable[GLOVES]
check(t and t.n == 1 and t.mats[DUST].n == 1 and t.mats[DUST].c == 2 and t.mats[LESSER].c == 1 and t.name == "Buyer's Gloves", "and to the gloves' own table")
check(chatHas("Disenchanted [Buyer's Gloves]: Lesser Magic Essence x1, Strange Dust x2."), "and said in chat: " .. strip(lastChat("Disenchanted", true) or "nothing"))
check(De.parseLoot("You receive item: " .. W.link(DUST) .. "x3.") == DUST and select(2, De.parseLoot("You receive item: " .. W.link(DUST) .. "x3.")) == 3, "a pushed item line reads too")

print("== 0.9.0: a cast that fails, one that gives nothing seen, and combat")
W.casts = {}
W.secureClick(De.button)
check(W.casts[1] == "Disenchant 0 2", "the next press: the bracers, now in slot 2")
W.fire("UNIT_SPELLCAST_START", "player", "cast-2", 13262)
W.fire("UNIT_SPELLCAST_FAILED", "player", "cast-2", 13262)
check(e2.de == nil, "the cast failed: nothing counted")
W.secureClick(De.button)
check(W.casts[2] == "Disenchant 0 2", "the next press aims at it again")
W.fire("UNIT_SPELLCAST_START", "player", "cast-3", 13262)
W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-3", 13262)
table.remove(W.bags[0], 2)
W.run(De.WAIT + 1)
check(e2.de ~= nil and e2.deUnread == true and next(e2.mats) == nil and db.sessions[3].de == 2 and db.detable[BRACERS] == nil, "no loot lines in 10 s: counted as disenchanted, not learned")
W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-x", 13262)
check(db.sessions[3].de == 2, "a disenchant no press aimed (cast by hand): not counted")
W.bags[0][#W.bags[0] + 1] = DAGGER -- (the dagger is out of the mail)
W.fire("BAG_UPDATE_DELAYED")
check(Dw.deButton:GetText() == "Disenchant next (1 left)", "the dagger is in the bags: 1 left")
W.combat = true
W.casts = {}
W.chat = {}
W.secureClick(De.button)
check(W.casts[1] == "" and chatHas("Nothing disenchanted: not in combat."), "in combat: the button does nothing, and says why")
W.combat = false
Dw.hide()
W.combat = true
Dw.show()
check(not Dw.frame:IsShown(), "the window does not open in combat")
W.combat = false

print("== 0.9.0: the key")
W.chat = {}
W.slash("dekey F9")
check(GetBindingKey("CLICK DisenchantFlipsDisenchantButton:LeftButton") == "F9" and chatHas("The disenchant key: F9."), "/df dekey F9 binds it")
Dw.show()
check(Dw.keyLabel:GetText() == "Key: F9", "the window shows the key")
W.slash("dekey none")
check(GetBindingKey("CLICK DisenchantFlipsDisenchantButton:LeftButton") == nil, "/df dekey none unbinds it")

print("== 0.9.0: sales from the mail, matched to the sessions oldest first")
db.sessions[2].mats = { [DUST] = 1 } -- (session 2 made one dust)
W.fire("MAIL_SHOW")
W.inbox = {
	{ sender = "Orgrimmar Auction House", subject = "Auction successful: Strange Dust (2)", money = 270, invoice = { kind = "seller", itemName = "Strange Dust", count = 2, bid = 300 } },
	{ sender = "Orgrimmar Auction House", subject = "Auction successful: Greater Magic Essence", money = 480, invoice = { kind = "seller", itemName = "Greater Magic Essence", count = 1, bid = 500 } },
}
TakeInboxMoney(1)
TakeInboxMoney(1) -- (a second click before it is answered)
W.run(0.3)
check(db.sessions[2].sold[DUST].count == 1 and db.sessions[2].sold[DUST].money == 135 and db.sessions[3].sold[DUST].count == 1, "2 dust sold for 2s 70c: one to session 2 (the oldest that made one), one to session 3")
check(#db.sales == 1 and db.sales[1].count == 2, "counted once, though clicked twice")
AutoLootMailItem(1)
W.run(0.3)
check(#db.sales == 2 and db.sales[2].other == 1 and next(db.sales[2].given) == nil, "a Greater Magic Essence no session made: written down, counted to none")
W.chat = {}
W.slash("sales")
check(chatHas("Material sales counted: 2.") and chatHas("Strange Dust x2 for 2s 70c (session 2: 1, session 3: 1)"), "/df sales lists them")

print("== 0.9.0: the figures")
local f = Se.figures(3)
-- session 3: 4 bought for 4s; 2 disenchanted (2 dust, 1 lesser); 1 dust sold for 1s 35c; the dagger (worth 4s 22c)
-- and the shield (a vendor's) not disenchanted
check(f.bought == 4 and f.spent == 400 and f.de == 2 and f.toDe == 1 and f.toVendor == 1 and f.made == 3 and f.unsold == 2, "bought 4, disenchanted 2, 1 to go, 1 for a vendor, 3 materials made, 2 unsold")
check(f.matsValue == math.floor((144 + 300) * 0.95 + 0.5) and f.soldMoney == 135 and f.leftWorth == 844, "unsold at today's prices after the cut: " .. Core.money(f.matsValue) .. "; sold 1s 35c")
check(f.profit == 135 - 400 and f.potential == 135 + f.matsValue + 844 - 400, "profit so far, and the potential profit")
Dw.view(3)
check(strip(Dw.linesLabel:GetText()):find("Sold: 1 for 1s 35c. Profit so far: ", 1, true) ~= nil and strip(Dw.linesLabel:GetText()):find("Potential profit: ", 1, true) ~= nil, "the window shows them")

print("== 0.9.0: your own drop rates")
local v = V.of(GLOVES)
check(v and v.source == "table", "ownRates 0 (to start with): the gloves' value is the table's")
local tip = table.concat(V.breakdown(v), " | ")
check(tip:find("Your own 1 disenchant of it gave: 100% Lesser Magic Essence x1, 100% Strange Dust x2.", 1, true) ~= nil, "its breakdown shows your own results beside it")
db.detable[GLOVES] = { n = 25, name = "Buyer's Gloves", mats = { [DUST] = { n = 20, c = 50 }, [LESSER] = { n = 5, c = 5 } } }
Core.set("ownRates", 25)
v = V.of(GLOVES)
check(v and v.source == "own" and v.ownN == 25 and math.abs(v.gross - (0.8 * 2.5 * 144 + 0.2 * 1 * 300)) < 1, "ownRates 25, 25 measured: your own rates make the value (80% x2.5 dust, 20% essence)")
check(V.sourceText(v):find("your own 25 disenchants", 1, true) ~= nil and table.concat(V.breakdown(v), " | "):find("Your own results, 25 disenchants of it", 1, true) ~= nil, "and say so")
Core.set("ownRates", 30)
check(V.of(GLOVES).source == "table", "ownRates 30: not enough yet, the table again")
Core.set("ownRates", 0)
W.chat = {}
W.slash("detable")
check(chatHas("Your own disenchant results: 1 item(s).") and chatHas("Buyer's Gloves: 25"), "/df detable lists the items measured")
W.slash("detable " .. W.link(GLOVES))
check(chatHas("Strange Dust: yours 80% x2.5; guide "), "/df detable <item>: its rates beside the guide table")
check(strip(Dw.ratesText()):find("1 item(s) measured", 1, true) ~= nil, "the window's line on them")

print("== 0.9.0: the mouse wheel tick box on the main window")
Win.refresh()
check(Win.wheelBox:GetChecked() == false and Win.wheelLabel:GetText() == "Mouse wheel buys", "a Mouse wheel buys tick box, unticked to start with")
Win.wheelBox:SetChecked(true) -- (a click ticks it before its OnClick runs, as in the game)
W.click(Win.wheelBox)
check(db.wheel == true, "ticking it turns the wheel on")
W.slash("wheel off")
check(db.wheel == false and Win.wheelBox:GetChecked() == false, "/df wheel off unticks it")

print("== 0.9.0: what a code review found (the disenchant button)")
-- (the bags now: a Hearthstone, the shield (for a vendor), the dagger at bag 0 slot 3; the dagger is next)
W.casts = {}
W.secureClick(De.button)
check(W.casts[1] == "Disenchant 0 3", "the dagger is next (bag 0, slot 3)")
W.bags[0][2], W.bags[0][3] = DAGGER, SHIELD -- (the bags sorted, no cast started)
W.secureClick(De.button)
check(W.casts[2] == "Disenchant 0 2", "the item moved before its cast began: the next press finds it again")
W.run(De.START + 0.5)
W.fire("UNIT_SPELLCAST_START", "player", "hand-1", 13262)
W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hand-1", 13262)
check(e3.de == nil and db.sessions[3].de == 2, "no cast started within 1.5 s of the press: a later Disenchant (by hand) is not taken for it")
C_SpellBook = { ContainsAnyDisenchantSpell = function() return false end }
W.chat = {}
W.secureClick(De.button)
check(W.casts[3] == "" and chatHas("this character does not know Disenchant"), "a character without Disenchant: a press does nothing, and says why")
C_SpellBook = nil
W.secureClick(De.button)
W.fire("UNIT_SPELLCAST_START", "player", "cast-4", 13262)
W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-4", 13262)
W.fire("LOOT_OPENED")
W.run(De.WAIT + 5) -- (auto loot off: the loot window waits for the player)
W.fire("CHAT_MSG_LOOT", "You receive loot: " .. W.link(DUST) .. "x3.")
check(e3.de ~= nil and e3.mats[DUST] == 3 and db.sessions[3].de == 2, "a loot window left open past 10 s: its lines still count to the dagger")
W.fire("LOOT_CLOSED")
check(db.sessions[3].de == 2, "the window closed: the reading goes on 2 s more (0.10.0: lines can come just after it)")
W.fire("CHAT_MSG_LOOT", "You receive loot: " .. W.link(LESSER) .. ".")
W.run(2.5)
check(db.sessions[3].de == 3 and db.detable[DAGGER] and db.detable[DAGGER].mats[DUST].c == 3 and e3.mats[LESSER] == 1, "a line just after the window closed still counts; then the disenchant is counted")
check(De.parseLoot("Something odd: %1$s") == nil, "a line that matches nothing reads as nothing, without an error")
local sales = #db.sales
W.fire("MAIL_SHOW")
W.inbox = { { sender = "Orgrimmar Auction House", subject = "Auction successful: Strange Dust", money = 140, invoice = { kind = "seller", itemName = "Strange Dust", count = 1, bid = 150 } } }
local realTake = W.inbox[1]
W.bagsFull = nil
Se.mailTaken(1) -- (the hook ran, but the game never gave the gold)
W.money = GetMoney() + 500
W.fire("PLAYER_MONEY") -- (gold from elsewhere: a vendor)
check(#db.sales == sales, "gold from elsewhere does not stand in for a sale mail that was not taken")
W.inbox = {}

print("== 0.10.0: materials read from the bags when no loot line reads")
local SOUL = 11083
P.note(SOUL, 543, 10, "faction")
local e5 = Bought(GLOVES, 3)
W.bags = { [0] = { 6948, GLOVES } }
W.bagCounts = nil
W.casts = {}
W.secureClick(De.button)
check(W.casts[1] == "Disenchant 0 2", "a press aims at the new gloves")
W.fire("UNIT_SPELLCAST_START", "player", "cast-5", 13262)
W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-5", 13262)
W.bags[0][2] = nil
W.chat = {}
W.fire("CHAT_MSG_LOOT", "Loot in a shape nobody expected: " .. W.link(SOUL) .. " times two")
W.giveToBags(SOUL, 2) -- (the dust lands in the bags; its chat line did not read)
W.run(3)
check(e5.mats[SOUL] == 2 and not e5.deUnread and db.sessions[3].mats[SOUL] == 2, "no loot line read, but the bags gained 2 Soul Dust: counted to the gloves and session 3")
check(chatHas("Soul Dust x2 (read from your bags)"), "and said so in chat")
W.bags = { [0] = { 6948, GLOVES } }
W.bagCounts = nil
local e6 = Bought(GLOVES, 3)
W.secureClick(De.button)
W.fire("UNIT_SPELLCAST_START", "player", "cast-6", 13262)
W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-6", 13262)
W.bags[0][2] = nil
W.chat = {}
W.fire("CHAT_MSG_LOOT", "Loot in a shape nobody expected: " .. W.link(SOUL) .. " times two")
W.run(De.WAIT + 1)
check(e6.deUnread == true and chatHas("no materials seen in chat or in your bags") and chatHas("A loot line that did not read: Loot in a shape nobody expected"), "nothing read either way: says so, and shows the line that did not read")
check(chatHas("/df addmats 3 <count> <material>"), "and how to add them by hand")

print("== 0.10.0: adding materials by hand")
db.sessions[4] = nil
local s4 = { n = 4, start = time(), spent = 500, count = 1, profit = 0, de = 1, mats = {}, sold = {} }
db.sessions[4] = s4
db.sales[#db.sales + 1] = { t = time() + 1, mat = SOUL, count = 2, money = 1000, given = {}, other = 2 }
W.chat = {}
W.slash("addmats 4 3 Soul Dust")
check(s4.mats[SOUL] == 3 and chatHas("Session 4: Soul Dust x3 made."), "/df addmats 4 3 Soul Dust")
check(s4.sold[SOUL] and s4.sold[SOUL].count == 2 and s4.sold[SOUL].money == 1000 and db.sales[#db.sales].other == 0, "a sale no session had made is given to it now")
W.slash("addmats 4 -5 Soul Dust")
check(s4.mats[SOUL] == 2, "a minus count takes some off, never below what was sold")
W.slash("addmats 4 2 Linen Cloth")
check(chatHas("Not a material: Linen Cloth"), "not a material: says so")

print("== 0.10.0: sold, gold on its way (the Auctions tab)")
W.ah.owned = {
	{ auctionID = 9001, itemID = GREATER, quantity = 1, unitPrice = 800, sold = true, incoming = 751 },
	{ auctionID = 9002, itemID = GREATER, quantity = 1, unitPrice = 800, sold = true, incoming = 744 },
	{ auctionID = 9003, itemID = GREATER, quantity = 1, unitPrice = 751, timeLeftSeconds = 7200 },
	{ auctionID = 9004, itemID = 6948, quantity = 1, unitPrice = 5, sold = true, incoming = 5 },
}
W.slash("addmats 4 auctions")
check(chatHas("Open the Auctions tab at the auction house first"), "/df addmats 4 auctions before the list was read: says how")
C_AuctionHouse.QueryOwnedAuctions({}) -- (the game's own Auctions tab asks)
W.run(0.5)
check(db.pending["9001"] and db.pending["9001"].money == 751 and db.pending["9002"] and db.pending["9003"] == nil and db.pending["9004"] == nil, "the sold rows of materials are read; the listed one and the non-material are not")
W.slash("addmats 4 auctions")
check(s4.mats[GREATER] == 3, "/df addmats 4 auctions: the 3 Greater Magic Essences up (2 sold, 1 listed) made by session 4")
local f4 = Se.figures(4)
check(f4.pendingCount == 2 and f4.pendingMoney == 1495 and f4.soldMoney == 1000, "session 4: 2 sold with the gold on its way, 14s 95c, beside the 10s already sold")
check(f4.potential == 1000 + 1495 + f4.matsValue - 500 and f4.profit == 1000 - 500, "they count in the potential profit, not in the profit")
check(table.concat(Se.lines(4), " "):find("Sold, gold on its way: 2 for 14s 95c", 1, true) ~= nil, "and the window says so")
C_AuctionHouse.QueryOwnedAuctions({})
W.run(0.5)
check(Se.figures(4).pendingCount == 2, "a second read of the list counts them once")
W.fire("MAIL_SHOW")
W.inbox = { { sender = "Orgrimmar Auction House", subject = "Auction successful: Greater Magic Essence", money = 751, invoice = { kind = "seller", itemName = "Greater Magic Essence", count = 1, bid = 800 } } }
W.press(function() TakeInboxMoney(1) end)
W.run(1)
f4 = Se.figures(4)
check(db.sales[#db.sales].mat == GREATER, "a sale mail that waited past 10 s for its gold is dropped, so a later mail in its place is not read as it")
check(f4.soldMoney == 1751 and f4.pendingCount == 1 and f4.pendingMoney == 744, "the mail's gold taken: one moves from on its way to sold, not counted twice")
C_AuctionHouse.QueryOwnedAuctions({})
W.run(0.5)
check(Se.figures(4).pendingCount == 1, "and the next read of the list does not bring it back")
W.chat = {}
W.slash("sales")
check(chatHas("Sold, gold on its way (from your Auctions tab): 1 for 7s 44c"), "/df sales shows what is on its way")
W.inbox = {}
W.ah.owned = {}
db.pending = {}
db.sessions[4] = nil

print("== 0.9.0: sessions carry across logins")
W.slash("session end")
check(Se.current() == nil, "/df session end")
Se.sync()
check(B.state.spent == 0, "nothing open: the buying side counts nothing")
Se.start(true)
Dw.hide()
Win.hide()
