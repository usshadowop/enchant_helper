--[[
	Disenchant Flips  -  the Ignore list and its menu (loaded after Value.lua, before Scan.lua; see the .toc)

	0.6.0, the owner's ask: "a menu called ignore that pops up where I can select items to ignore if needed."

	An item on the list (by item ID, so every version of it, whatever its random suffix) is never a deal: the scanner
	passes over its rows (Scan.lua) and a press never buys it (Buy.lua). Its tooltip lines and /df value still work.
	Kept in the saved settings: DisenchantFlipsDB.ignore[itemID] = { name, link, t = time() when added }.

	The menu (/df ignore, the window's "Ignore list" button): every item on the Deals list now, the most profit first,
	then every item already ignored; a tick beside each. Ticked: ignored. An item can also be dropped on its slot, or
	shift-clicked into /df ignore. Elsewhere: the right-click menu of a row of the Deals list (Menu.lua), and the
	"Ignore item" button of the warning before a purchase (Buy.lua), put that item on the list.

	0.7.0, the owner's ask: "Let me open the ignore list and remove items that are currently added." The "Show" button
	switches to the ignored items alone (I.onlyIgnored; the right-click menu's "Open the Ignore list" opens it so), each
	ignored row has a Remove button, and a right-click on a row opens the same menu as on a deal. A removed item stays
	listed, unticked, until the list is closed, so a slip can be undone.
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local Print = Core.Print
local V = DF.Value

local I = {}
DF.Ignore = I

local function List()
	local db = Core.db()
	if not db then return {} end
	if type(db.ignore) ~= "table" then db.ignore = {} end
	return db.ignore
end
I.entries = List

-- an item ID from an ID, an item link or an item string
local function IdOf(item)
	if type(item) == "number" then return item end
	if type(item) ~= "string" or item == "" then return nil end
	local n = tonumber(item)
	if n then return n end
	local id = C_Item.GetItemInfoInstant(item)
	return id
end
I.idOf = IdOf

function I.has(itemID)
	local db = Core.db()
	return itemID ~= nil and db ~= nil and type(db.ignore) == "table" and db.ignore[itemID] ~= nil
end

-- told of every change: fn(itemID, ignored)
local listeners = {}
function I.onChange(fn) listeners[#listeners + 1] = fn end
local function Changed(id, on)
	for _, fn in ipairs(listeners) do fn(id, on) end
	if I.refresh then I.refresh() end
	if DF.Window then DF.Window.refresh() end
end

-- what to call an item: its name (from the client, the link, or what was saved)
local function NameOf(id, link, name)
	local n = C_Item.GetItemInfo(id)
	if n then return n end
	if type(link) == "string" then n = link:match("%[(.-)%]") end
	return n or name or ("item " .. tostring(id))
end
I.nameOf = NameOf

-- put an item on the list; true when it was not on it
function I.add(item, link, name)
	local id = IdOf(item)
	if not id then return false end
	local list = List()
	if list[id] then return false end
	if not link then
		local _, l = C_Item.GetItemInfo(id)
		link = l or (type(item) == "string" and item:find("|H") and item) or nil
	end
	list[id] = { name = NameOf(id, link, name), link = link, t = time() }
	Changed(id, true)
	return true
end

-- items taken off the list since the menu was opened: still shown there, unticked, so a slip can be undone
local recent = {}

-- take it off the list; true when it was on it
function I.remove(item)
	local id = IdOf(item)
	local list = List()
	if not id or not list[id] then return false end
	recent[id] = { link = list[id].link, name = list[id].name }
	list[id] = nil
	Changed(id, false)
	return true
end

function I.toggle(item, link, name)
	local id = IdOf(item)
	if not id then return nil end
	if I.has(id) then I.remove(id) return false end
	I.add(id, link, name)
	return true
end

function I.count()
	local n = 0
	for _ in pairs(List()) do n = n + 1 end
	return n
end

-- what the menu lists: the items on the Deals list now (the most profit first), then the ignored ones not among them
-- (by name), and those unticked since the menu was opened. Each: { itemID, link, name, ignored, noTSM (TradeSkillMaster has no disenchant value for it) }
function I.candidates(onlyIgnored)
	if onlyIgnored == nil then onlyIgnored = I.onlyIgnored end
	local out, seen = {}, {}
	local function Add(id, link, name)
		if seen[id] then return end
		seen[id] = true
		local tsm, loaded = V.tsmDestroy(id)
		out[#out + 1] = { itemID = id, link = link, name = NameOf(id, link, name), ignored = I.has(id), noTSM = loaded and not tsm and V.tsmHasData() }
	end
	if DF.Scan and not onlyIgnored then
		for _, d in ipairs(DF.Scan.list()) do Add(d.itemID, d.link, d.name) end
	end
	local rest = {}
	for id, e in pairs(List()) do
		if not seen[id] then rest[#rest + 1] = { id = id, link = e.link, name = NameOf(id, e.link, e.name) } end
	end
	for id, e in pairs(recent) do
		if not seen[id] and not I.has(id) then rest[#rest + 1] = { id = id, link = e.link, name = NameOf(id, e.link, e.name) } end
	end
	table.sort(rest, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
	for _, e in ipairs(rest) do Add(e.id, e.link, e.name) end
	return out
end

-- the menu ---------------------------------------------------------------------------------
local WIDTH, PAD, ROWS, ROW_H = 340, 12, 12, 20

local frame = CreateFrame("Frame", "DisenchantFlipsIgnoreFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
frame:SetSize(WIDTH, 128 + ROWS * ROW_H + 40)
frame:SetFrameStrata("DIALOG")
frame:SetToplevel(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetClampedToScreen(true)
frame:SetPoint("CENTER", UIParent, "CENTER", 360, 40)
frame:Hide()
if frame.SetBackdrop then
	frame:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 14,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	frame:SetBackdropColor(0, 0, 0, 0.9)
end
frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
if UISpecialFrames then table.insert(UISpecialFrames, "DisenchantFlipsIgnoreFrame") end -- (Escape closes it)
I.frame = frame

local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", PAD, -10)
title:SetText("Ignore")
local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 2, 2)
close:SetScript("OnClick", function() frame:Hide() end)
I.closeButton = close

local help = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
help:SetPoint("TOPLEFT", PAD, -30)
help:SetWidth(WIDTH - 2 * PAD)
help:SetJustifyH("LEFT")
help:SetJustifyV("TOP")
help:SetText("Ticked items are left out of the deals and never bought. Untick one, or press Remove, to bring it back; right-click a row for more. The deals listed now come first, then what you ignored before. |cffff9900No TSM value|r: TradeSkillMaster has no disenchant value for it (it may not be disenchantable).")

-- the slot: drop an item on it to ignore it
local slot = CreateFrame("Button", "DisenchantFlipsIgnoreSlot", frame)
slot:SetSize(30, 30)
slot:SetPoint("TOPLEFT", PAD, -86)
slot:RegisterForClicks("LeftButtonUp")
local slotArt = slot:CreateTexture(nil, "BACKGROUND")
slotArt:SetAllPoints(slot)
slotArt:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
slot:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
local slotText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
slotText:SetPoint("LEFT", slot, "RIGHT", 8, 0)
slotText:SetWidth(130)
slotText:SetJustifyH("LEFT")
slotText:SetText("Drop an item here to ignore it.")

-- the view: the deals and the ignored items, or the ignored items alone
I.onlyIgnored = false
local view = CreateFrame("Button", "DisenchantFlipsIgnoreView", frame, "UIPanelButtonTemplate")
view:SetSize(140, 22)
view:SetPoint("TOPRIGHT", -PAD, -90)
view:SetScript("OnClick", function()
	I.onlyIgnored = not I.onlyIgnored
	I.page = 1
	I.refresh()
end)
view:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText("Show", 1, 1, 1)
	GameTooltip:AddLine("Switches between the deals listed now with the ignored items, and the ignored items alone.", 0.9, 0.9, 0.9, true)
	GameTooltip:Show()
end)
view:SetScript("OnLeave", function() GameTooltip:Hide() end)
I.viewButton = view
local function TakeCursor()
	local kind, id, link = GetCursorInfo()
	if kind ~= "item" then return false end
	ClearCursor()
	if I.add(id, link) then Print("Ignoring %s. Untick it in the Ignore list (/df ignore) to bring it back.", link or NameOf(id)) end
	return true
end
slot:SetScript("OnReceiveDrag", function() TakeCursor() end)
slot:SetScript("OnClick", function() TakeCursor() end)
I.slot = slot

local function ShowItemTip(owner, e)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	if e.link then GameTooltip:SetHyperlink(e.link) elseif e.itemID then GameTooltip:SetHyperlink("item:" .. e.itemID) end
	GameTooltip:AddLine(e.ignored and "Ignored: click (or Remove) to bring it back." or "Click to ignore it.", 0.9, 0.9, 0.9, true)
	GameTooltip:AddLine("Right-click: a menu (ignore or remove it, the value math in chat).", 0.7, 0.7, 0.7, true)
	GameTooltip:Show()
end

I.rows = {}
I.page = 1
for i = 1, ROWS do
	local row = CreateFrame("Button", nil, frame)
	row:SetSize(WIDTH - 2 * PAD, ROW_H)
	row:SetPoint("TOPLEFT", PAD, -124 - (i - 1) * ROW_H)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	local tick = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
	tick:SetSize(20, 20)
	tick:SetPoint("LEFT", 0, 0)
	row.tick = tick
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.name:SetPoint("LEFT", 24, 0)
	row.name:SetWidth(WIDTH - 2 * PAD - 24 - 80)
	row.name:SetJustifyH("LEFT")
	if row.name.SetWordWrap then row.name:SetWordWrap(false) end
	row.note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.note:SetPoint("RIGHT", -64, 0)
	row.note:SetWidth(80)
	row.note:SetJustifyH("RIGHT")
	-- (on an ignored row: takes it off the list)
	local remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
	remove:SetSize(60, 18)
	remove:SetPoint("RIGHT", 0, 0)
	remove:SetText("Remove")
	remove:SetScript("OnClick", function()
		local e = row.entry
		if not e then return end
		if I.remove(e.itemID) then Print("%s is no longer ignored.", e.link or e.name) end
		I.refresh()
	end)
	row.remove = remove
	-- (a click on the tick or anywhere on the row turns it over; the state shown always comes from the list)
	local function Flip()
		local e = row.entry
		if not e then return end
		I.toggle(e.itemID, e.link, e.name)
		I.refresh()
	end
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnClick", function(_, mouse)
		local e = row.entry
		if mouse == "RightButton" then
			if e then DF.Menu.forItem(e.itemID, e.link, e.name) end
			return
		end
		Flip()
	end)
	tick:SetScript("OnClick", Flip)
	row:SetScript("OnEnter", function(self) if self.entry then ShowItemTip(self, self.entry) end end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	row:Hide()
	I.rows[i] = row
end

local pageText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
pageText:SetPoint("BOTTOM", 0, 16)
I.pageLabel = pageText
local prev = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
prev:SetSize(70, 22)
prev:SetPoint("BOTTOMLEFT", PAD, 10)
prev:SetText("Previous")
prev:SetScript("OnClick", function() I.page = math.max(1, I.page - 1); I.refresh() end)
I.prevButton = prev
local nxt = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
nxt:SetSize(70, 22)
nxt:SetPoint("BOTTOMRIGHT", -PAD, 10)
nxt:SetText("Next")
nxt:SetScript("OnClick", function() I.page = I.page + 1; I.refresh() end)
I.nextButton = nxt

function I.refresh()
	if not frame:IsShown() or not Core.db() then return end
	local list = I.candidates()
	local pages = math.max(1, math.ceil(#list / ROWS))
	I.page = math.min(math.max(1, I.page), pages)
	for i, row in ipairs(I.rows) do
		local e = list[(I.page - 1) * ROWS + i]
		row.entry = e
		if e then
			row.tick:SetChecked(e.ignored)
			row.name:SetText(e.link or e.name)
			row.name:SetTextColor(e.ignored and 0.6 or 1, e.ignored and 0.6 or 1, e.ignored and 0.6 or 1)
			row.note:SetText(e.noTSM and "|cffff9900No TSM value|r" or "")
			row.remove:SetShown(e.ignored)
			row:Show()
		else
			row:Hide()
		end
	end
	view:SetText(I.onlyIgnored and "Show: deals too" or "Show: ignored only")
	if #list == 0 then
		pageText:SetText(I.onlyIgnored and "Nothing is ignored." or "Nothing to show: no deals now, nothing ignored.")
	else
		pageText:SetText(("%d ignored. Page %d of %d."):format(I.count(), I.page, pages))
	end
	prev:SetEnabled(I.page > 1)
	nxt:SetEnabled(I.page < pages)
end

-- onlyIgnored: true, the ignored items alone; false, the deals too; nil, as it was left
function I.show(onlyIgnored)
	if not Core.db() then return end
	if onlyIgnored ~= nil then I.onlyIgnored, I.page = onlyIgnored and true or false, 1 end
	if not frame:IsShown() then recent = {} end -- (opened anew: only what is ignored, and the deals)
	frame:Show()
	if frame.Raise then frame:Raise() end
	I.refresh()
end
function I.hide() frame:Hide() end
function I.toggleMenu()
	if frame:IsShown() then I.hide() else I.show() end
end

-- the deals move while it is open: read again every 2 seconds
frame:SetScript("OnUpdate", function(self, elapsed)
	self.acc = (self.acc or 0) + (elapsed or 0)
	if self.acc >= 2 then
		self.acc = 0
		I.refresh()
	end
end)

-- /df ignore [<item> | list]
Core.command("ignore", function(rest)
	rest = rest or ""
	if rest == "" then I.toggleMenu() return end
	if rest:lower() == "list" then
		local n = 0
		for id, e in pairs(List()) do
			n = n + 1
			Print("  %s", e.link or NameOf(id, e.link, e.name))
		end
		Print("%d item(s) ignored. /df ignore opens the list; /df ignore <item> puts one on it or takes it off.", n)
		return
	end
	local id = IdOf(rest)
	if not id then Print("/df ignore <shift-click an item, or its item ID>: put it on the Ignore list, or take it off.") return end
	local on = I.toggle(id, rest:find("|H") and rest or nil)
	local _, link = C_Item.GetItemInfo(id)
	Print("%s %s.", link or (rest:find("|H") and rest) or NameOf(id), on and "is ignored now: never a deal, never bought" or "is no longer ignored")
end, "/df ignore: the Ignore list (tick items to leave them out). /df ignore <item>: put one on it or take it off. /df ignore list: in chat")
