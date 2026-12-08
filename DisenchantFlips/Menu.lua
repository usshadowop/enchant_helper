--[[
	Disenchant Flips  -  the right-click menu (loaded after Buy.lua, before Tooltip.lua; see the .toc)

	0.7.0, the owner's ask: "Have right click pop up a context menu that lets me add an item to the ignore list. Let me
	open the ignore list and remove items that are currently added as well."

	A small frame of the addon's own at the mouse, a button a line: the game's own menus (UIDropDownMenu, MenuUtil) are
	not used, so nothing of the game's is touched (and a click on the addon's own button is a hardware event, so
	"Buy this one" may buy, as a click on the row does). One menu at a time; Escape, Cancel, a choice, or opening it
	elsewhere closes it.

	M.open(title, entries): entries are { text = "...", func = function() end, disabled = true/nil, tip = "..." }.
	Used by a right-click on a row of the Deals list (Window.lua) and on a row of the Ignore list (Ignore.lua):
	M.forItem(item, deal) builds the entries for an item.
]]

local DF = _G.DisenchantFlips
local Core = DF.Core

local M = {}
DF.Menu = M

local WIDTH, PAD, LINE_H, LINES = 220, 8, 20, 8

local frame = CreateFrame("Frame", "DisenchantFlipsContextMenu", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
frame:SetSize(WIDTH, 2 * PAD + 18)
frame:SetFrameStrata("FULLSCREEN_DIALOG")
frame:SetToplevel(true)
frame:EnableMouse(true)
frame:SetClampedToScreen(true)
frame:Hide()
if frame.SetBackdrop then
	frame:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 14,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	frame:SetBackdropColor(0, 0, 0, 0.95)
end
if UISpecialFrames then table.insert(UISpecialFrames, "DisenchantFlipsContextMenu") end -- (Escape closes it)
M.frame = frame

local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
title:SetPoint("TOPLEFT", PAD, -PAD)
title:SetWidth(WIDTH - 2 * PAD)
title:SetJustifyH("LEFT")
if title.SetWordWrap then title:SetWordWrap(false) end
M.title = title

M.buttons = {}
for i = 1, LINES do
	local b = CreateFrame("Button", "DisenchantFlipsContextMenuButton" .. i, frame)
	b:SetSize(WIDTH - 2 * PAD, LINE_H)
	b:SetPoint("TOPLEFT", PAD, -PAD - 16 - (i - 1) * LINE_H)
	b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.label:SetPoint("LEFT", 6, 0)
	b.label:SetWidth(WIDTH - 2 * PAD - 12)
	b.label:SetJustifyH("LEFT")
	b:SetScript("OnClick", function(self)
		local e = self.entry
		if not e or e.disabled then return end
		frame:Hide()
		if e.func then e.func() end
	end)
	b:SetScript("OnEnter", function(self)
		local e = self.entry
		if not e or not e.tip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(e.text, 1, 1, 1)
		GameTooltip:AddLine(e.tip, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:Hide()
	M.buttons[i] = b
end

-- open the menu at the mouse: a title line, then a button for each entry (Cancel is added last)
function M.open(text, entries)
	if GameTooltip then GameTooltip:Hide() end
	title:SetText(text or "")
	local list = {}
	for _, e in ipairs(entries or {}) do list[#list + 1] = e end
	list[#list + 1] = { text = "Cancel" }
	local n = math.min(#list, LINES)
	if #list > LINES then list[LINES] = list[#list] end -- (never more than fits: Cancel stays)
	for i, b in ipairs(M.buttons) do
		local e = i <= n and list[i] or nil
		b.entry = e
		if e then
			b.label:SetText(e.text)
			if e.disabled then b.label:SetTextColor(0.5, 0.5, 0.5) else b.label:SetTextColor(1, 1, 1) end
			b:Show()
		else
			b:Hide()
		end
	end
	frame:SetHeight(2 * PAD + 16 + n * LINE_H)
	local x, y = GetCursorPosition()
	local scale = (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale - 10, y / scale + 10)
	frame:Show()
	if frame.Raise then frame:Raise() end
end

function M.close() frame:Hide() end
function M.isOpen() return frame:IsShown() end

-- the entry whose text starts with `start` (tests, and anything that wants to press one)
function M.find(start)
	for _, b in ipairs(M.buttons) do
		if b:IsShown() and b.entry and b.entry.text:sub(1, #start) == start then return b end
	end
end

-- the menu for an item: on or off the Ignore list, the math, the Ignore list itself; with a deal, buying it
function M.forItem(itemID, link, name, deal)
	local I = DF.Ignore
	local what = link or (name and name ~= "" and name) or I.nameOf(itemID, link, name)
	local entries = {}
	if deal and not I.has(itemID) then
		local why = DF.Buy.why(deal)
		entries[#entries + 1] = { text = "Buy this one", disabled = why ~= nil,
			tip = why and ("Not now: " .. why .. ".") or "Buys this listing, as a click on the row does.",
			func = function()
				local ok, no = DF.Buy.buy(deal, "row")
				if not ok then Core.Print("Not bought: %s.", tostring(no)) end
			end }
	end
	if I.has(itemID) then
		entries[#entries + 1] = { text = "Remove from the Ignore list", tip = "It can be a deal and be bought again.",
			func = function()
				if I.remove(itemID) then Core.Print("%s is no longer ignored.", what) end
			end }
	else
		entries[#entries + 1] = { text = "Add to the Ignore list", tip = "Never a deal, never bought (every version of it). The Ignore list takes it off again.",
			func = function()
				if I.add(itemID, link, name) then
					Core.Print("Ignoring %s: never a deal, never bought. Right-click it in the Ignore list (/df ignore) to take it off.", what)
				end
			end }
	end
	entries[#entries + 1] = { text = "Show the value math in chat", tip = "How its disenchant value is worked out, material by material (/df value).",
		func = function() Core.run("value", link or ("item:" .. itemID)) end }
	if not (I.frame and I.frame:IsShown()) then
		entries[#entries + 1] = { text = "Open the Ignore list", tip = "What is ignored now; remove items from it there.",
			func = function() I.show(true) end }
	end
	M.open(what, entries)
end
