--[[
	Disenchant Flips  -  lines on item tooltips (loaded after Value.lua; see the .toc)

	On any weapon or armor that can be disenchanted (green, blue, purple):

	    Disenchant (after 5% cut)             4s 22c   <- Value.of's net, and where its prices came from
	    Buy at or under (20% margin)          3s 37c
	    Vendor pays more                     16s 14c   <- only when it does

	Holding Shift adds what the value is made of: each material with its chance, count and price.

	Forever's tooltips take extra lines through TooltipDataProcessor.AddTooltipPostCall (the forever branch,
	Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua). An error in here must never break the game's tooltip: it is
	caught, and said once in chat.
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local D = DF.Data
local V = DF.Value
local P = DF.Prices

local T = {}
DF.Tooltip = T

local LABEL = "|cff9d7bff%s|r"        -- the addon's colour, for the left side
local GREY = "|cff9d9d9d%s|r"
local WHITE = "|cffffffff%s|r"

local function L(text) return LABEL:format(text) end

-- the lines for an item: a list of { left, right }, or nil when there is nothing to show
function T.lines(item)
	local v, why = V.of(item)
	if not v then
		if type(why) == "string" and why:match("^no price for") then
			return { { L("Disenchant"), GREY:format("no price yet (open the auction house)") } }
		elseif why == "no table row and no TSM value" then
			return { { L("Disenchant"), GREY:format("no value (needs TSM)") } }
		end
		return nil
	end
	local out = {}
	local src = v.source == "tsm" and "TSM" or (v.kind == "live" and "live") or (v.kind == "last" and Core.age(v.age) .. " old") or "TSM prices"
	out[#out + 1] = { L(("Disenchant (after %s%% cut)"):format(tostring(v.cut))), WHITE:format(Core.money(v.net)) .. " " .. GREY:format(src) }
	if v.best == "vendor" then
		out[#out + 1] = { L("Vendor pays more"), WHITE:format(Core.money(v.vendor)) }
		out[#out + 1] = { L("Buy under the vendor price"), WHITE:format(Core.money(v.maxBuy)) }
	else
		out[#out + 1] = { L(("Buy at or under (%s%% margin)"):format(tostring(v.margin))), WHITE:format(Core.money(v.maxBuy)) }
	end
	if IsShiftKeyDown() and v.source == "table" then
		for _, part in ipairs(v.parts) do
			out[#out + 1] = { GREY:format(("  %s x %s %s"):format(V.pct(part.chance), tostring(part.count), D.MATS[part.itemID] or "?")),
				GREY:format(Core.money(part.price) .. " each") }
		end
	end
	return out
end

local warned = false
function T.add(tooltip)
	local db = Core.db()
	if not (db and db.tooltip) then return end
	if not (tooltip and tooltip.GetItem and tooltip.AddDoubleLine) then return end
	local _, link, id = tooltip:GetItem()
	local item = link or id
	if not item then return end
	local ok, lines = pcall(T.lines, item)
	if not ok then
		if not warned then
			warned = true
			Core.Print("a tooltip error (said once): %s", tostring(lines))
		end
		return
	end
	if not lines then return end
	for _, l in ipairs(lines) do tooltip:AddDoubleLine(l[1], l[2]) end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip) T.add(tooltip) end)
end
