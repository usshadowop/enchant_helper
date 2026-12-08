-- The disenchant table (Data.lua) and which auction house you are at (House.lua).
local env = ...
local W, check, lastChat, DF = env.W, env.check, env.lastChat, env.DF
local D, H = DF.Data, DF.House

print("== the disenchant table")
local n = 0
for _ in pairs(D.MATS) do n = n + 1 end
check(n == 24 and #D.MAT_ORDER == 24, "24 materials: 5 dusts, 10 essences, 8 shards, the Nexus Crystal")
local listed = {}
for _, id in ipairs(D.MAT_ORDER) do listed[id] = true end
local allListed = true
for id in pairs(D.MATS) do if not listed[id] then allListed = false end end
check(allListed, "every material is in the order /df prices lists them")
check(D.MATS[10940] == "Strange Dust" and D.MATS[10939] == "Greater Magic Essence" and D.MATS[10978] == "Small Glimmering Shard",
	"the three IDs checked in the game: 10940 Strange Dust, 10939 Greater Magic Essence, 10978 Small Glimmering Shard")

local ok, prevReq, prevIlvl = true, 0, 0
for i, r in ipairs(D.ROWS) do
	if r.req[1] ~= prevReq + 1 or r.ilvl[1] ~= prevIlvl + 1 then ok = false end
	prevReq, prevIlvl = r.req[2], r.ilvl[2]
	if not (D.MATS[r.dust[1]] and D.MATS[r.ess[1]] and (r.shard == nil or D.MATS[r.shard])) then ok = false end
	if (i == 1) ~= (r.shard == nil) then ok = false end
end
check(ok and prevReq == 60, "the rows cover required levels 1 to 60 and item levels from 1 up, with no gap; only the first has no shard")

local r, i, by = D.rowFor(14, 19)
check(i == 2 and by == "req" and r.dust[1] == 10940 and r.dust[2] == 2.5 and r.ess[1] == 10939 and r.shard == 10978,
	"required level 14 (Buccaneer's Bracers): row 2, 2.5 Strange Dust, Greater Magic Essence, Small Glimmering Shard")
r, i, by = D.rowFor(0, 28)
check(i == 4 and by == "ilvl", "no required level: the item level decides (28: row 4, Soul Dust)")
r, i, by = D.rowFor(1, 9)
check(i == 1 and by == "ilvl", "a required level of 1 counts as none")
r, i = D.rowFor(60, 70)
check(i == 11 and r.nexus, "required level 60: the last row, where a blue can give a Nexus Crystal")
check(D.rowFor(nil, nil) == nil, "no levels at all: no row")

local function sum(list) local s = 0; for _, o in ipairs(list) do s = s + o.chance end return s end
local armor = D.outcomes(D.ROWS[2], 2, "armor", 19)
check(#armor == 3 and armor[1].chance == 0.75 and armor[2].chance == 0.20 and armor[3].chance == 0.05 and math.abs(sum(armor) - 1) < 1e-9,
	"green armor: dust 75%, essence 20%, shard 5%")
local weapon = D.outcomes(D.ROWS[2], 2, "weapon", 19)
check(weapon[1].chance == 0.20 and weapon[2].chance == 0.75 and weapon[3].chance == 0.05, "green weapons: dust 20%, essence 75%, shard 5%")
local first = D.outcomes(D.ROWS[1], 2, "armor", 10)
check(#first == 2 and first[1].chance == 0.80 and first[2].chance == 0.20, "the first row (no shard): armor dust 80%, essence 20%")
local blue = D.outcomes(D.ROWS[6], 3, "armor", 38)
check(#blue == 1 and blue[1].itemID == 11139 and blue[1].chance == 1, "a blue: one shard of its row, every time")
local blueTop = D.outcomes(D.ROWS[11], 3, "weapon", 63)
check(#blueTop == 2 and blueTop[2].itemID == 20725 and math.abs(sum(blueTop) - 1) < 1e-9, "a blue of level 51+: its shard, or a Nexus Crystal 0.5% of the time")
check(D.outcomes(D.ROWS[2], 3, "armor", 18) == nil, "a blue under item level 20: no row (the sources disagree)")
check(D.outcomes(D.ROWS[9], 4, "weapon", 50) == nil, "a purple: no row (nobody says how many shards)")

print("== which auction house: your faction's (5%) or the neutral one (15%)")
H.reset()
W.zone, W.subzone = "Orgrimmar", "The Drag"
check(H.current() == "faction" and H.cut() == 5 and H.name() == "Horde AH", "in Orgrimmar: the Horde AH, 5%")
W.zone, W.subzone = "Stranglethorn Vale", "Booty Bay"
H.reset()
check(H.current() == "neutral" and H.cut() == 15 and H.name() == "neutral AH", "in Booty Bay: the neutral AH, 15%")
W.zone, W.subzone = "Tanaris", "Gadgetzan"
H.reset()
check(H.current() == "neutral", "in Gadgetzan too")
W.zone, W.subzone = "Orgrimmar", ""
W.fire("ZONE_CHANGED_NEW_AREA")
check(H.current() == "faction", "a zone change is noticed")
W.chat = {}
W.slash("ah neutral")
check(H.current() == "neutral" and lastChat("neutral AH (15% cut, set by hand)", true) ~= nil, "/df ah neutral sets it by hand")
W.slash("ah auto")
check(H.current() == "faction", "/df ah auto goes back to the zone")
W.slash("ah")
check(lastChat("Decided by: Orgrimmar", true) ~= nil, "/df ah says what decided it")
DisenchantFlipsDB.cutNeutral = 12
check(H.cut("neutral") == 12, "the cuts are settings")
DisenchantFlipsDB.cutNeutral = 15
