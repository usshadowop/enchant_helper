-- The materials' live prices (Prices.lua): read at the auction house every 15 s, averaged with the bait guard, kept per
-- house, falling back to the last reading, then TradeSkillMaster; and the warm-up.
local env = ...
local W, check, lastChat, DF = env.W, env.check, env.lastChat, env.DF
local P, D, G = DF.Prices, DF.Data, DF.Gate
local db = DisenchantFlipsDB
db.scan = false -- (the scanner has its own tests, scan_tests.lua: here only the materials' reading uses the auction house)

local function sends() local n = 0; for _, s in ipairs(W.ah.sendLog or {}) do if s.name == "SearchForItemKeys" then n = n + 1 end end return n end

W.zone, W.subzone = "Orgrimmar", ""
DF.House.reset()
-- listed now: Strange Dust 1s 44c, Greater Magic Essence 5s 4c, Small Glimmering Shard 4s 54c (the owner's TSM
-- figures, 1.60.1); Soul Dust has two listings, the cheapest counts
W.ah.setCommodity(10940, { { unitPrice = 144, quantity = 274 } })
W.ah.setCommodity(10939, { { unitPrice = 504, quantity = 40 } })
W.ah.setCommodity(10978, { { unitPrice = 454, quantity = 12 } })
W.ah.setCommodity(11083, { { unitPrice = 900, quantity = 5 }, { unitPrice = 850, quantity = 3 } })

print("== nothing is read while the auction house is shut")
W.run(30)
check(sends() == 0, "no request with the auction house shut")
check(P.price(10940) == nil, "no price yet (and no TSM value): nil")

print("== the auction house opens: one request for every material at once")
W.fire("AUCTION_HOUSE_SHOW")
check(sends() == 1 and W.ah.sendLog[#W.ah.sendLog].keys == 24, "one SearchForItemKeys for all 24 materials, sent at once")
W.run(0.5)
local p, kind, age, n = P.price(10940)
check(p == 144 and kind == "live" and n == 1, "Strange Dust: 1s 44c, live, from one reading")
check(P.price(11083) == 850, "Soul Dust: the cheapest of its listings")
check(P.price(11176) == nil, "Dream Dust, not listed: no reading, no price")
check(P.state.lastGot == 4, "the answer gave four materials")

print("== every 15 seconds, when the gate is open")
W.run(10)
check(sends() == 1, "nothing more within 15 s")
W.run(5)
check(sends() == 2, "the second reading at 15 s")
W.run(14)
W.ah.lastSend = W.now + 2 -- (someone else's request holds the gate for two seconds, just before the next reading is due)
W.run(1)
check(sends() == 2, "the gate is shut when the next reading is due: it waits")
W.run(2)
check(sends() == 3, "and goes when the gate opens")
W.run(1)
p, kind, age, n = P.price(10940)
check(p == 144 and n == 3, "three readings now")

print("== the bait guard: a reading far under the others is left out")
W.ah.setCommodity(10940, { { unitPrice = 60, quantity = 1 } }) -- one Strange Dust at 60c, a bait
W.run(15)
p, kind, age, n = P.price(10940)
check(sends() == 4 and p == 144 and n == 3, "1s 44c still: the 60c reading is more than 20% under the median")
W.ah.setCommodity(10940, { { unitPrice = 130, quantity = 200 } }) -- the market moves down a little
W.run(15)
p, kind, age, n = P.price(10940)
-- (the readings now: 63 s ago at 144, 48 s and 31 s ago at 144, 16 s ago the bait at 60, 1 s ago at 130)
check(p == math.floor((144 * 2 + 130) / 3 + 0.5) and n == 3,
	"the average of the last minute: a reading within 20% counts, the bait does not, nor one over a minute old (" .. tostring(p) .. ")")
db.average = 300
p, kind, age, n = P.price(10940)
check(p == math.floor((144 * 3 + 130) / 4 + 0.5) and n == 4, "with the average set to 5 minutes, the oldest counts too (0.1.0's way)")
db.average = 60

print("== an answer that is not ours is left alone")
W.run(14)
local was = P.state.answers
W.ah.browse = { { itemKey = { itemID = 2589, itemLevel = 5, itemSuffix = 0 }, minPrice = 50, totalQuantity = 3 } }
G.take("materials", { house = "faction" })
W.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check(G.busy() ~= nil and G.busy().who == "materials" and P.state.answers == was, "a browse answer with none of the materials: still waiting for ours")
W.ah.browse = { { itemKey = { itemID = 11176, itemLevel = 0, itemSuffix = 0 }, minPrice = 0, totalQuantity = 0 } }
W.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check(G.busy() == nil and P.state.answers == was + 1, "an answer that names a material, even with none listed, is ours")
W.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check(P.state.answers == was + 1, "a browse answer with nothing of ours in flight is nobody's")
local timeouts = G.state.timeouts
G.take("materials", { house = "faction" })
W.run(4)
check(G.busy() ~= nil, "an answer 4 s late is still waited for")
W.run(2)
check((G.busy() == nil or G.busy().at > GetTime() - 5) and G.state.timeouts == timeouts + 1, "a missing answer is given up on after 5 s")

print("== an empty list, or an answer with no price in it, is no reading")
W.run(2) -- (the reading that was due is sent and answered; the next is 13 s off)
was, timeouts = P.state.answers, G.state.timeouts
local warmLast = db.warm.faction.last
check(G.busy() == nil and warmLast ~= nil, "nothing in flight; the warm-up has its last reading")
W.ah.browse = {}
G.take("materials", { house = "faction" })
W.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check(G.busy() ~= nil and P.state.answers == was, "the list is announced while it is still empty: waited on")
W.run(0.3)
W.ah.browse = { { itemKey = { itemID = 10940, itemLevel = 0, itemSuffix = 0 }, minPrice = 130, totalQuantity = 200 } }
W.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check(G.busy() == nil and P.state.answers == was + 1 and P.state.lastGot == 1, "its rows a moment later are the answer")
check(db.warm.faction.last > warmLast, "and a reading: the warm-up counts it")
warmLast = db.warm.faction.last
W.ah.browse = {}
G.take("materials", { house = "faction" })
W.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
W.run(P.EMPTY - 0.2)
check(G.busy() ~= nil, "a list that stays empty: still waited on just under a second later")
W.run(0.3)
check(G.busy() == nil and P.state.answers == was + 2 and P.state.lastGot == 0 and G.state.timeouts == timeouts, "after a second it is the answer (nothing is listed): not waited out to the 5 s")
check(db.warm.faction.last == warmLast, "but no reading: the warm-up does not count it")
W.ah.browse = { { itemKey = { itemID = 11176, itemLevel = 0, itemSuffix = 0 }, minPrice = 0, totalQuantity = 0 } }
G.take("materials", { house = "faction" })
W.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check(G.busy() == nil and P.state.answers == was + 3 and db.warm.faction.last == warmLast, "nor an answer that names a material with no price")

print("== the auction house closes: no more requests")
W.fire("AUCTION_HOUSE_CLOSED")
local before = sends()
W.run(30)
check(sends() == before, "nothing is sent with it shut")
p, kind = P.price(10940)
check(kind == "live", "half a minute later the price is still live (readings of the last minute)")
W.run(31)
p, kind, age = P.price(10940)
check(p == 130 and kind == "last" and age >= 60, "a minute after the last reading: that reading, with its age (" .. tostring(age) .. " s)")
W.run(300)
p, kind, age = P.price(10940)
check(p == 130 and kind == "last" and age >= 300, "after 5 minutes: the last reading, with its age (" .. tostring(age) .. " s)")

print("== TradeSkillMaster only for a material never read here")
W.tsm.DBMarket = { [11176] = 1500, [10940] = 999 }
p, kind = P.price(11176)
check(p == 1500 and kind == "tsm", "Dream Dust, never read: TSM's DBMarket, marked as TSM")
p, kind = P.price(10940)
check(p == 130 and kind == "last", "Strange Dust: our own last reading beats TSM's figure")
W.noTSM = true
check(P.price(11176) == nil, "no TSM loaded: no price")
W.noTSM = false

print("== each house has its own readings")
W.zone, W.subzone = "Stranglethorn Vale", "Booty Bay"
DF.House.reset()
p, kind = P.price(10940)
check(p == 999 and kind == "tsm", "at the neutral AH the Horde AH's readings do not count (TSM fills in)")
W.zone, W.subzone = "Orgrimmar", ""
DF.House.reset()
check(P.price(10940) == 130, "back at the Horde AH, its own")

print("== the warm-up: a few minutes of readings before anything is bought")
db.warm = {}
local done, sofar, need = P.warmState()
check(not done and sofar == 0 and need == 180, "no readings: not warmed up (180 s needed)")
W.fire("AUCTION_HOUSE_SHOW")
W.run(61)
done, sofar = P.warmState()
check(not done and sofar >= 59 and sofar <= 61, "a minute in: not yet (" .. tostring(sofar) .. " s)")
W.run(125)
done = P.warmState()
check(done, "three minutes of readings: warmed up")
W.fire("AUCTION_HOUSE_CLOSED")
W.run(120)
W.fire("AUCTION_HOUSE_SHOW")
W.run(1)
check(P.warmState(), "two minutes at the mailbox and back: still warmed up")
W.fire("AUCTION_HOUSE_CLOSED")
W.run(330)
W.fire("AUCTION_HOUSE_SHOW")
W.run(1)
done, sofar = P.warmState()
check(not done and sofar <= 2, "more than 5 minutes away: it starts again (the warm-up's gap is 5 minutes, whatever the price average)")
W.fire("AUCTION_HOUSE_CLOSED")

print("== /df prices, /df check, /df help")
W.chat = {}
W.slash("prices")
check(lastChat("Strange Dust: 1s 30c (live", true) ~= nil or lastChat("Strange Dust: ", true) ~= nil, "/df prices lists Strange Dust")
check(lastChat("Dream Dust: 15s (TSM)", true) ~= nil, "a TSM price says so")
local lines = 0
for _, l in ipairs(W.chat) do if l:find("^.-:  ") then lines = lines + 1 end end
check(lines == 24, "one line per material (" .. lines .. ")")
W.chat = {}
W.slash("check")
check(lastChat("24 materials, 24 named as expected, 0 differ, 0 not loaded yet", true) ~= nil, "/df check: every ID gives the name expected")
W.items[11083].name = "Something Else"
W.chat = {}
W.slash("check")
check(lastChat("11083: the client says Something Else, the addon expects Soul Dust", true) ~= nil and lastChat("1 differ", true) ~= nil, "a wrong ID is named")
W.items[11083].name = "Soul Dust"
W.chat = {}
W.slash("help")
check(lastChat("Materials at the Horde AH:", true) ~= nil and lastChat("/df value", true) ~= nil, "/df help says the state of things and lists the commands")
W.chat = {}
W.slash("prices")
check(lastChat("live: the average of the last 1 min", true) ~= nil, "/df prices says how far back the live price reaches")
db.scan = true
