--[[
	Disenchant Flips  -  which auction house you are at, and its cut (loaded after DisenchantFlips.lua; see the .toc)

	Forever has two kinds of auction house (Item Sniper's House.lua, from the Forever guides and the owner):
	* your faction's, in the capitals: it takes 5% of a sale;
	* the neutral one, shared by both factions, reached from Booty Bay, Gadgetzan and Everlook (one market): 15%.

	The game does not say which one is open: AUCTION_HOUSE_SHOW carries nothing, and C_AuctionHouse has no call for it
	(the forever branch's API documentation, 1.60.1). So it is told from where you are: in Stranglethorn Vale (or its
	Cape), Tanaris or Winterspring, or in the subzone Booty Bay, Gadgetzan or Everlook, the neutral house; anywhere else,
	your faction's. The names are the English ones the client gives. /df ah says what the addon sees; /df ah neutral or
	/df ah faction sets it by hand for this session (/df ah auto goes back), for another language or a place the list
	does not know.

	The owner wants both houses, each with the math of the one in use: the cut (House.cut) and the material prices
	(Prices.lua keeps each house's readings apart).
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local Print = Core.Print

local H = {}
DF.House = H

H.NEUTRAL_ZONES = { ["stranglethorn vale"] = true, ["the cape of stranglethorn"] = true, ["tanaris"] = true, ["winterspring"] = true }
H.NEUTRAL_SUBZONES = { ["booty bay"] = true, ["gadgetzan"] = true, ["everlook"] = true }

local override = nil -- "neutral" / "faction" while set by hand (this session only)
local cache = {}

local function Lower(s) return type(s) == "string" and s:lower() or nil end

-- what the client says about where you are: zone, subzone, and the names of the maps you are on
function H.where()
	local w = { maps = {} }
	w.zone = type(GetRealZoneText) == "function" and GetRealZoneText() or nil
	w.subzone = type(GetSubZoneText) == "function" and GetSubZoneText() or nil
	if C_Map and C_Map.GetBestMapForUnit and C_Map.GetMapInfo then
		local id, guard = C_Map.GetBestMapForUnit("player"), 0
		while id and id > 0 and guard < 8 do
			local info = C_Map.GetMapInfo(id)
			if not info then break end
			w.maps[#w.maps + 1] = { id = id, name = info.name }
			id, guard = info.parentMapID, guard + 1
		end
	end
	return w
end

-- "neutral" or "faction" from a where() table, and the name that decided it
function H.detect(w)
	w = w or H.where()
	if Lower(w.subzone) and H.NEUTRAL_SUBZONES[Lower(w.subzone)] then return "neutral", w.subzone end
	if Lower(w.zone) and H.NEUTRAL_ZONES[Lower(w.zone)] then return "neutral", w.zone end
	for _, m in ipairs(w.maps or {}) do
		local n = Lower(m.name)
		if n and (H.NEUTRAL_ZONES[n] or H.NEUTRAL_SUBZONES[n]) then return "neutral", m.name end
	end
	return "faction", w.zone
end

-- "neutral" or "faction" for where you are now (worked out at most once a second)
function H.current()
	if override then return override end
	local now = GetTime()
	if not cache.at or now - cache.at >= 1 then
		cache.at = now
		cache.kind, cache.why = H.detect()
	end
	return cache.kind or "faction"
end
function H.reset() cache.at = nil end

-- the cut of a house (the one you are at, if none is named), in percent
function H.cut(kind)
	local db = Core.db()
	kind = kind or H.current()
	if kind == "neutral" then return db and db.cutNeutral or 15 end
	return db and db.cutFaction or 5
end

-- "Horde AH" / "neutral AH"
function H.name(kind)
	kind = kind or H.current()
	if kind == "neutral" then return "neutral AH" end
	local fac = type(UnitFactionGroup) == "function" and UnitFactionGroup("player") or nil
	return (type(fac) == "string" and fac ~= "" and fac ~= "Neutral") and (fac .. " AH") or "faction AH"
end

-- "Horde AH (5% cut)", for chat
function H.text()
	return ("%s (%s%% cut%s)"):format(H.name(), tostring(H.cut()), override and ", set by hand" or "")
end

-- "auto" (told from where you are), or "neutral" / "faction" while set by hand
function H.mode() return override or "auto" end

-- set it (/df ah, the window's buttons): "auto", "neutral" or "faction"; says so in chat
function H.set(mode)
	if mode == "neutral" or mode == "faction" then
		override = mode
		Print("Auction house: taken as the %s for this session (/df ah auto: tell it from where you are).", H.text())
	elseif mode == "auto" then
		override = nil
		H.reset()
		Print("Auction house: told from where you are again. Now: %s.", H.text())
	end
end

-- /df ah [neutral | faction | auto]
Core.command("ah", function(rest)
	local word = (rest or ""):lower():match("^%s*(%S*)")
	if word == "neutral" or word == "faction" or word == "auto" then
		H.set(word)
	else
		H.reset()
		local w = H.where()
		local _, why = H.detect(w)
		Print("Auction house: %s.%s Zone: %s; subzone: %s.", H.text(), (not override and why) and (" Decided by: %s."):format(tostring(why)) or "",
			tostring(w.zone), tostring(w.subzone))
	end
end, "/df ah [neutral|faction|auto]: which auction house the math uses (told from where you are)")

-- a new zone: tell the house afresh at the next price that asks
for _, e in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_ENTERING_WORLD", "AUCTION_HOUSE_SHOW" }) do
	Core.on(e, H.reset)
end
