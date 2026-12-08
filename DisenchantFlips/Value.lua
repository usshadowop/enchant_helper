--[[
	Disenchant Flips  -  what an item is worth disenchanted (loaded after Prices.lua; see the .toc)

	Value.of(item) works it out for an item ID or link (docs/PLAN.md, section 1):

	    disenchant value = sum over what it can give of (chance x average count x the material's price)   -- "gross"
	    after the cut    = disenchant value x (1 - the house's cut)                                         -- "net"
	    buy at or under  = after the cut x (1 - margin)                                                     -- "maxBuy"

	* The materials' prices are Prices.price's: live readings first, TradeSkillMaster only for a material never read.
	  The worst source among them goes with the value (`kind`): "live", "last" (with the oldest age), or "tsm".
	* An item the table has no row for (purples, blues under item level 20) takes TradeSkillMaster's own disenchant
	  value, `Destroy` ("the value of the items you would receive by destroying it, on average"), marked "tsm".
	* The vendor price is a floor: an item the vendor pays more for is worth that (`best` = "vendor"). Seen in the game:
	  Staff of Orgrimmar, disenchant value 10s 68c, vendor 16s 14c. The vendor price is certain, so buying under it
	  needs no margin: maxBuy is then the vendor price less 1c.
	* No value (nil and the reason) when the item cannot be disenchanted, the client has not loaded it yet, or a material
	  it needs has no price at all.
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local Print = Core.Print
local D = DF.Data
local P = DF.Prices

local V = {}
DF.Value = V

local RANK = { live = 1, last = 2, tsm = 3 }

-- item data the client has not loaded yet: ask for it, at most once every 5 s per item (quick start, section 8: the
-- answer can come inside the request; asking again from there would never end)
local asked = {}
local function Request(id)
	local t = GetTime()
	if asked[id] and t - asked[id] < 5 then return end
	asked[id] = t
	if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
end

-- what the client says about an item: a table, or nil and why not
function V.item(item)
	local id = C_Item.GetItemInfoInstant(item)
	if not id then return nil, "unknown item" end
	local name, link, quality, itemLevel, minLevel, _, _, _, equipLoc, _, sellPrice, classID = C_Item.GetItemInfo(item)
	if not name then
		Request(id)
		return nil, "loading"
	end
	local kind = (classID == D.WEAPON and "weapon") or (classID == D.ARMOR and "armor") or nil
	return { itemID = id, name = name, link = link, quality = quality, itemLevel = itemLevel, minLevel = minLevel, equipLoc = equipLoc,
		vendor = (type(sellPrice) == "number" and sellPrice > 0) and sellPrice or 0, classID = classID, kind = kind }
end

-- can it be disenchanted at all?
function V.disenchantable(info)
	return info and info.kind ~= nil and D.QUALITY[info.quality] ~= nil and not D.NO_DE_SLOTS[info.equipLoc or ""]
		and not D.NO_DE_ITEMS[info.itemID]
end

-- TradeSkillMaster's own disenchant value for an item (its `Destroy` price): copper, or nil when it has none. The
-- second value says whether TradeSkillMaster is there at all (with it missing every item would have none).
function V.tsmDestroy(itemID)
	local tsm = _G.TSM_API and _G.TSM_API.GetCustomPriceValue
	if not tsm or not itemID then return nil, false end
	local ok, d = pcall(tsm, "Destroy", "i:" .. itemID)
	if ok and type(d) == "number" and not Core.IsSecret(d) and d > 0 then return d, true end
	return nil, true
end

-- does TradeSkillMaster have prices for this game at all? (installed but with no data for Forever, it has no
-- disenchant value for any item, and "none" would say nothing.) Yes when it has a market value for any material.
-- Asked again at most once a minute.
local tsmData = { at = -100, yes = false }
function V.tsmHasData()
	local tsm = _G.TSM_API and _G.TSM_API.GetCustomPriceValue
	if not tsm then return false end
	local t = GetTime()
	if t - tsmData.at < 60 then return tsmData.yes end
	tsmData.at, tsmData.yes = t, false
	for _, id in ipairs(D.MAT_ORDER) do
		local ok, v = pcall(tsm, "DBMarket", "i:" .. id)
		if ok and type(v) == "number" and not Core.IsSecret(v) and v > 0 then tsmData.yes = true break end
	end
	return tsmData.yes
end
function V.forgetTSMData() tsmData.at = -100 end

-- Before a purchase (0.6.0, the owner's ask): what is worth a second look about a deal's item, in a sentence; nil when
-- nothing is. TradeSkillMaster having no disenchant value at all (it may not be disenchantable: some greens are not),
-- or its value far under ours (the settings warnNoTSM and warnOverTSM). A deal the vendor pays more for is certain:
-- never warned about. With TradeSkillMaster not loaded, or with no prices for this game, there is nothing to compare
-- with: no warning.
function V.warning(d)
	if not d or d.best == "vendor" or d.source == "tsm" then return nil end
	local tsm, loaded = V.tsmDestroy(d.itemID)
	if not loaded then return nil end
	local db = Core.db()
	if not tsm then
		if db.warnNoTSM == false or not V.tsmHasData() then return nil end
		return "TradeSkillMaster has no disenchant value for it at all. Some greens cannot be disenchanted: check that this one can."
	end
	local over = tonumber(db.warnOverTSM) or 0
	local gross = d.gross or (d.worth and d.cut and d.worth / (1 - d.cut / 100)) -- (TSM's figure has no cut: compare before it)
	if over > 0 and gross and gross > tsm * (1 + over / 100) then
		return ("Its disenchant value here, %s before the cut, is %d%% over TradeSkillMaster's %s."):format(Core.money(gross),
			math.floor((gross / tsm - 1) * 100 + 0.5), Core.money(tsm))
	end
	return nil
end

local function Finish(v, house)
	local db = Core.db()
	v.cut = DF.House.cut(house)
	v.net = v.gross * (1 - v.cut / 100)
	v.margin = db.margin or 20
	v.deBuy = math.floor(v.net * (1 - v.margin / 100))
	v.gross, v.net = math.floor(v.gross + 0.5), math.floor(v.net + 0.5)
	if v.vendor > v.net then
		v.best, v.worth, v.maxBuy = "vendor", v.vendor, v.vendor - 1
	else
		v.best, v.worth, v.maxBuy = "disenchant", v.net, math.max(v.deBuy, v.vendor - 1)
	end
	return v
end

-- what a list of outcomes (Data.outcomes) is worth before the cut: the sum, each material's share, the worst price
-- source among them and the oldest age of a price read earlier; or nil and why not (a material with no price)
function V.gross(outcomes, house)
	local gross, parts, worst, kind, age = 0, {}, 0, nil, nil
	for _, o in ipairs(outcomes) do
		local price, k, a, n = P.price(o.itemID, house)
		if not price then return nil, ("no price for %s"):format(D.MATS[o.itemID] or tostring(o.itemID)) end
		parts[#parts + 1] = { itemID = o.itemID, chance = o.chance, count = o.count, price = price, kind = k, age = a, n = n,
			value = o.chance * o.count * price }
		gross = gross + o.chance * o.count * price
		if RANK[k] > worst then worst, kind = RANK[k], k end
		if k == "last" then age = math.max(age or 0, a or 0) end
	end
	return gross, parts, kind, age
end

-- the most a table row can make any item worth buying at, at a house: the highest of its green armor, green weapon
-- and blue values, after the cut and the margin. The scanner stops reading a band's listings there (Scan.lua). 0 when
-- none of them has a price.
function V.rowBuy(row, house)
	house = house or DF.House.current()
	local best = 0
	local keep = (1 - DF.House.cut(house) / 100) * (1 - (Core.db().margin or 20) / 100)
	for _, c in ipairs({ { 2, "armor" }, { 2, "weapon" }, { 3, "armor" } }) do
		local outcomes = D.outcomes(row, c[1], c[2], 60)
		local gross = outcomes and V.gross(outcomes, house)
		if gross and gross * keep > best then best = gross * keep end
	end
	return math.floor(best)
end

-- the value of an item (an ID or a link); `house` is "faction" / "neutral" (the one you are at, if nil)
function V.of(item, house)
	local info, why = V.item(item)
	if not info then return nil, why end
	if not V.disenchantable(info) then return nil, "cannot be disenchanted" end
	house = house or DF.House.current()
	local row, rowNo, by = D.rowFor(info.minLevel, info.itemLevel)
	local outcomes = D.outcomes(row, info.quality, info.kind, info.itemLevel)
	-- (0.9.0: once the item has `ownRates` disenchants of your own, what they gave replaces the table: Disenchant.lua)
	local least = tonumber(Core.db().ownRates) or 0
	local own, ownN = nil, nil
	if least > 0 and DF.Disenchant then own, ownN = DF.Disenchant.outcomes(info.itemID, least) end
	-- (class: "armor" / "weapon"; kind: where the prices came from, "live" / "last" / "tsm")
	local v = { itemID = info.itemID, name = info.name, link = info.link, quality = info.quality, class = info.kind,
		itemLevel = info.itemLevel, minLevel = info.minLevel, vendor = info.vendor, row = rowNo, by = by, house = house }
	if own and #own > 0 then
		local gross, parts, kind, age = V.gross(own, house)
		if gross then
			v.source, v.gross, v.parts, v.kind, v.age, v.ownN = "own", gross, parts, kind, age, ownN
			return Finish(v, house)
		end
	end
	if not outcomes then
		-- nothing in the table: TradeSkillMaster's own disenchant value
		local tsm = _G.TSM_API and _G.TSM_API.GetCustomPriceValue
		local ok, d = false, nil
		if tsm then ok, d = pcall(tsm, "Destroy", "i:" .. info.itemID) end
		if not (ok and type(d) == "number" and d > 0) then
			return nil, row and "no table row and no TSM value" or "no table row for its level"
		end
		v.source, v.kind, v.gross, v.parts = "tsm", "tsm", d, {}
		return Finish(v, house)
	end
	local gross, parts, kind, age = V.gross(outcomes, house)
	if not gross then return nil, parts end -- (parts: why not)
	v.source, v.gross, v.parts, v.kind, v.age = "table", gross, parts, kind, age
	return Finish(v, house)
end

-- where a value's prices came from, in a few words: "live prices", "prices read 12 min ago", "TSM"
function V.sourceText(v)
	if v.source == "tsm" then return "TSM's disenchant value" end
	if v.source == "own" then
		return ("your own %d disenchants, %s"):format(v.ownN or 0, v.kind == "live" and "live prices" or v.kind == "last"
			and ("prices read " .. Core.age(v.age) .. " ago") or "TSM prices")
	end
	if v.kind == "live" then return "live prices" end
	if v.kind == "last" then return ("prices read %s ago"):format(Core.age(v.age)) end
	return "TSM prices"
end

local function Pct(x) return ("%g%%"):format(math.floor(x * 1000 + 0.5) / 10) end
V.pct = Pct

-- How a value is worked out, a line at a time, for the tooltips in the window (0.7.0, the owner's ask: "give me a math
-- breakdown of the disenchant values ... so I can see how the math is being generated"). Each material: the chance of
-- it, how many, its price and where that came from, what that adds; then the disenchant value, the auction house's cut,
-- the margin, the vendor, and with a buyout the profit. The same figures as V.of, so the lines add up to its numbers
-- (each rounded to the copper, as money is shown).
function V.breakdown(v, buyout)
	local M = Core.money
	local out = { "|cffffd100How the value is worked out:|r" }
	if v.source == "tsm" then
		out[#out + 1] = ("No table row for its level (%s): TradeSkillMaster's disenchant value, %s."):format(
			v.by == "req" and ("required level " .. tostring(v.minLevel)) or ("item level " .. tostring(v.itemLevel)), M(v.gross))
	elseif v.source == "own" then
		out[#out + 1] = ("Your own results, %d disenchants of it (/df detable):"):format(v.ownN or 0)
	else
		out[#out + 1] = (("%s %s, table row %s (by %s):"):format(D.QUALITY[v.quality] or "?", v.class or "?", tostring(v.row),
			v.by == "req" and ("required level " .. tostring(v.minLevel)) or ("item level " .. tostring(v.itemLevel))):gsub("^%l", string.upper))
	end
	if v.source ~= "tsm" then
		for _, part in ipairs(v.parts or {}) do
			out[#out + 1] = ("  %s x %s %s at %s (%s) = %s"):format(Pct(part.chance), ("%g"):format(math.floor(part.count * 10 + 0.5) / 10), D.MATS[part.itemID] or "?",
				M(part.price), P.kindText(part.kind, part.age, part.n), M(math.floor(part.value + 0.5)))
		end
		out[#out + 1] = ("Disenchant value (the sum): %s"):format(M(v.gross))
		local tsm = V.tsmDestroy(v.itemID)
		if tsm then out[#out + 1] = ("  (TradeSkillMaster's disenchant value, to compare: %s)"):format(M(math.floor(tsm + 0.5))) end
	end
	-- (0.9.0: what your own disenchants of it gave, beside the table, until they replace it)
	if v.source ~= "own" and DF.Disenchant then
		local own, n = DF.Disenchant.outcomes(v.itemID, 1)
		if own then
			local bits = {}
			for _, o in ipairs(own) do
				bits[#bits + 1] = ("%s %s x%g"):format(Pct(o.chance), D.MATS[o.itemID] or "?", math.floor(o.count * 10 + 0.5) / 10)
			end
			out[#out + 1] = ("Your own %d disenchant%s of it gave: %s."):format(n, n == 1 and "" or "s", table.concat(bits, ", "))
		end
	end
	out[#out + 1] = ("  - the auction house cut, %s%%: %s, what the materials bring in"):format(tostring(v.cut), M(v.net))
	out[#out + 1] = ("  - your margin, %s%%: %s"):format(tostring(v.margin), M(v.deBuy))
	if v.best == "vendor" then
		out[#out + 1] = ("A vendor pays %s, more than disenchanting: worth %s."):format(M(v.vendor), M(v.worth))
	else
		out[#out + 1] = ("A vendor pays %s: worth %s disenchanted."):format(M(v.vendor), M(v.worth))
	end
	out[#out + 1] = ("Buy at or under %s%s."):format(M(v.maxBuy),
		(v.best ~= "vendor" and v.maxBuy > v.deBuy) and " (just under the vendor price, which is more than the margin leaves)" or "")
	if buyout then
		out[#out + 1] = ("Buyout %s: profit %s (worth minus buyout)."):format(M(buyout), M(v.worth - buyout))
	end
	return out
end

-- /df value <item>
Core.command("value", function(rest)
	if not rest or rest == "" then Print("/df value <shift-click an item>: what it is worth disenchanted, and how that is made up.") return end
	local v, why = V.of(rest)
	if not v then
		Print("%s: %s.", rest, why == "loading" and "the client has not loaded it yet; try again in a moment" or tostring(why))
		return
	end
	Print("%s: disenchant %s, %s after the %s%% cut (%s). Vendor %s. Buy at or under %s%s.", v.link or v.name, Core.money(v.gross), Core.money(v.net),
		tostring(v.cut), V.sourceText(v), Core.money(v.vendor), Core.money(v.maxBuy),
		v.best == "vendor" and " (the vendor pays more than disenchanting)" or (" (" .. tostring(v.margin) .. "% margin)"))
	if v.source == "table" then
		Print("  %s %s, row %d (by %s):", D.QUALITY[v.quality] or "?", v.class or "?", v.row,
			v.by == "req" and ("required level " .. tostring(v.minLevel)) or ("item level " .. tostring(v.itemLevel)))
		for _, part in ipairs(v.parts) do
			Print("  %s x %s %s at %s (%s) = %s", Pct(part.chance), tostring(part.count), D.MATS[part.itemID] or "?", Core.money(part.price),
				P.kindText(part.kind, part.age, part.n), Core.money(part.value))
		end
	end
end, "/df value <item>: what an item is worth disenchanted, and how that is made up")
