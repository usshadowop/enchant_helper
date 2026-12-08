--[[
	Disenchant Flips  -  what disenchanting gives (loaded after DisenchantFlips.lua; see the .toc)

	The table is data, not code, so that measured results can replace it later (docs/PLAN.md, section 5). Where each
	figure comes from:

	* The rows (which dust, essence and shard an item of a given level gives, and how many) and the armor and weapon
	  splits: Forever guides (wow-professions.com's Forever disenchanting guide; forevermastery.com). Not Blizzard's, not
	  checked in the game yet. TradeSkillMaster's Forever version agrees on one item: Buccaneer's Bracers of Spirit
	  (green armor, required level 14) at 4s 40c, against 4s 44c from this table with the same prices (owner, 1.60.1).
	* Counts are the middle of each range: 1-2 is 1.5, 2-5 is 3.5.
	* The row goes by the required level; an item with none goes by its item level (the second column). One source says
	  the game goes by item level, and finds the two give the same row for 96.6% of items.
	* The first row has no shard: armor gives dust 80% of the time, weapons essence 80% (Forever item databases).
	* Blue: one shard of the row, every time; a Nexus Crystal about 0.5% of the time from required level 51 on.
	  Below item level 20 the sources disagree (a blue weapon of item level 18 gave 3 Greater Magic Essence in another
	  addon's records), so those have no row here and use TradeSkillMaster's figure.
	* Purple: shards up to required level 50, a Nexus Crystal above, but no source says how many: no row here either.
	* Every material's item ID was checked against Wowhead's Forever database; Strange Dust, Greater Magic Essence and
	  Small Glimmering Shard also in the game (/df check prints what the client calls each).
]]

local DF = _G.DisenchantFlips
local D = {}
DF.Data = D

-- the materials, in the order /df prices lists them
D.MAT_ORDER = {
	10940, 11083, 11137, 11176, 16204,                      -- dust: Strange, Soul, Vision, Dream, Illusion
	10938, 10939, 10998, 11082, 11134, 11135, 11174, 11175, 16202, 16203, -- essences, lesser and greater
	10978, 11084, 11138, 11139, 11177, 11178, 14343, 14344, -- shards, small and large
	20725,                                                  -- Nexus Crystal
}
D.MATS = {
	[10940] = "Strange Dust", [11083] = "Soul Dust", [11137] = "Vision Dust", [11176] = "Dream Dust", [16204] = "Illusion Dust",
	[10938] = "Lesser Magic Essence", [10939] = "Greater Magic Essence",
	[10998] = "Lesser Astral Essence", [11082] = "Greater Astral Essence",
	[11134] = "Lesser Mystic Essence", [11135] = "Greater Mystic Essence",
	[11174] = "Lesser Nether Essence", [11175] = "Greater Nether Essence",
	[16202] = "Lesser Eternal Essence", [16203] = "Greater Eternal Essence",
	[10978] = "Small Glimmering Shard", [11084] = "Large Glimmering Shard",
	[11138] = "Small Glowing Shard", [11139] = "Large Glowing Shard",
	[11177] = "Small Radiant Shard", [11178] = "Large Radiant Shard",
	[14343] = "Small Brilliant Shard", [14344] = "Large Brilliant Shard",
	[20725] = "Nexus Crystal",
}
D.NEXUS = 20725

-- the rows: required level, item level (for an item with no required level), dust and essence { itemID, average
-- count }, the shard's itemID (nil: none), and whether a blue can give a Nexus Crystal instead
D.ROWS = {
	{ req = { 1, 10 }, ilvl = { 1, 15 }, dust = { 10940, 1.5 }, ess = { 10938, 1.5 } },
	{ req = { 11, 15 }, ilvl = { 16, 20 }, dust = { 10940, 2.5 }, ess = { 10939, 1.5 }, shard = 10978 },
	{ req = { 16, 20 }, ilvl = { 21, 25 }, dust = { 10940, 5 }, ess = { 10998, 1.5 }, shard = 10978 },
	{ req = { 21, 25 }, ilvl = { 26, 30 }, dust = { 11083, 1.5 }, ess = { 11082, 1.5 }, shard = 11084 },
	{ req = { 26, 30 }, ilvl = { 31, 35 }, dust = { 11083, 3.5 }, ess = { 11134, 1.5 }, shard = 11138 },
	{ req = { 31, 35 }, ilvl = { 36, 40 }, dust = { 11137, 1.5 }, ess = { 11135, 1.5 }, shard = 11139 },
	{ req = { 36, 40 }, ilvl = { 41, 45 }, dust = { 11137, 3.5 }, ess = { 11174, 1.5 }, shard = 11177 },
	{ req = { 41, 45 }, ilvl = { 46, 50 }, dust = { 11176, 1.5 }, ess = { 11175, 1.5 }, shard = 11178 },
	{ req = { 46, 50 }, ilvl = { 51, 55 }, dust = { 11176, 3.5 }, ess = { 16202, 1.5 }, shard = 14343 },
	{ req = { 51, 55 }, ilvl = { 56, 60 }, dust = { 16204, 1.5 }, ess = { 16203, 1.5 }, shard = 14344, nexus = true },
	{ req = { 56, 60 }, ilvl = { 61, 1000 }, dust = { 16204, 3.5 }, ess = { 16203, 2 }, shard = 14344, nexus = true },
}

-- greens: how often each comes (a row with no shard uses `noShard`)
D.GREEN = {
	armor = { dust = 0.75, ess = 0.20, shard = 0.05 },
	weapon = { dust = 0.20, ess = 0.75, shard = 0.05 },
	noShard = {
		armor = { dust = 0.80, ess = 0.20 },
		weapon = { dust = 0.20, ess = 0.80 },
	},
}
D.BLUE_NEXUS = 0.005 -- a blue of a row that has it gives a Nexus Crystal this often, its shard otherwise
D.BLUE_MIN_ILVL = 20 -- blues under this item level: the sources disagree, so no row (TradeSkillMaster's figure)

-- item classes (GetItemInfo's 12th return) and qualities that can be disenchanted
D.WEAPON, D.ARMOR = 2, 4
D.QUALITY = { [2] = "green", [3] = "blue", [4] = "purple" }
-- slots that are armor but are never disenchanted [unverified]: shirts and tabards
D.NO_DE_SLOTS = { INVTYPE_BODY = true, INVTYPE_TABARD = true }

-- Green (and better) weapons and armor that cannot be disenchanted (0.6.0): left out of everything (no value, no
-- tooltip line, never a deal). The client has no call that says whether an item can be disenchanted, so this is a
-- list. Where it comes from:
-- * The wands an Enchanter makes. warcraft.wiki.gg's Disenchanting page lists "Wands crafted by an Enchanter" among
--   what cannot be disenchanted, and its talk page gives the reason (craft, disenchant, craft again would level the
--   skill for free). That page is general and not about Forever: not checked in the game. The item IDs are from
--   warcraft.wiki.gg's item pages (11288, 11289, 11290; 11287 from an item database's page for it).
-- Not in the list, though the same page names them: reputation-vendor gear, archaeology gear (not in this game) and
-- tabards (D.NO_DE_SLOTS). Reputation gear has no one list for Forever; an item the game refuses to disenchant can be
-- put on the Ignore list (Ignore.lua), and TradeSkillMaster having no disenchant value for an item is warned about
-- before it is bought (Buy.lua).
D.NO_DE_ITEMS = {
	[11287] = "Lesser Magic Wand",
	[11288] = "Greater Magic Wand",
	[11289] = "Lesser Mystic Wand",
	[11290] = "Greater Mystic Wand",
}

-- the row for an item: by required level, or by item level when it has none. Returns the row, its number, and "req"
-- or "ilvl" (which decided it).
function D.rowFor(minLevel, itemLevel)
	if type(minLevel) == "number" and minLevel > 1 then
		for i, r in ipairs(D.ROWS) do
			if minLevel >= r.req[1] and minLevel <= r.req[2] then return r, i, "req" end
		end
		return D.ROWS[#D.ROWS], #D.ROWS, "req" -- (over 60: the last row)
	end
	if type(itemLevel) == "number" and itemLevel > 0 then
		for i, r in ipairs(D.ROWS) do
			if itemLevel >= r.ilvl[1] and itemLevel <= r.ilvl[2] then return r, i, "ilvl" end
		end
	end
	return nil
end

-- what a row gives an item of this quality and kind ("armor" / "weapon"): a list of { itemID, chance, count }, or nil
-- when the table has nothing for it (purples, low blues)
function D.outcomes(row, quality, kind, itemLevel)
	if not row then return nil end
	if quality == 2 then
		local split = row.shard and D.GREEN[kind] or D.GREEN.noShard[kind]
		if not split then return nil end
		local out = {
			{ itemID = row.dust[1], chance = split.dust, count = row.dust[2] },
			{ itemID = row.ess[1], chance = split.ess, count = row.ess[2] },
		}
		if row.shard then out[#out + 1] = { itemID = row.shard, chance = split.shard, count = 1 } end
		return out
	elseif quality == 3 then
		if not row.shard or (type(itemLevel) == "number" and itemLevel < D.BLUE_MIN_ILVL) then return nil end
		if row.nexus then
			return { { itemID = row.shard, chance = 1 - D.BLUE_NEXUS, count = 1 }, { itemID = D.NEXUS, chance = D.BLUE_NEXUS, count = 1 } }
		end
		return { { itemID = row.shard, chance = 1, count = 1 } }
	end
	return nil
end
