--[[
	Disenchant Flips  -  the minimap button (loaded last; see the .toc)

	* Left-click: the Disenchant Flips window, open or closed. Right-click: the options (Options > AddOns > Enchant
	  Helper). Drag it around the edge of the minimap to move it; where it sits is kept.
	* Shown to start with. The options' "Minimap button", the window's button or /df minimap on|off hides it.
	* The icon is the one the AddOns list shows for the addon (the .toc's IconTexture, Trade_Engraving).
	* The layout is Item Sniper's (quick start, section 11; LibDBIcon's): 31x31, the dark disc and the icon centred, the
	  ring 50x50 from the top left corner. It starts further round the edge than Item Sniper's (225 against 200
	  degrees), so the two do not sit on each other when both are installed.

	Saved: DisenchantFlipsDB.minimap = { show = true|false, angle = degrees around the minimap, 0 = east, 90 = north }.
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local Print = Core.Print

local MM = {}
DF.Minimap = MM

MM.ICON = "Interface\\Icons\\Trade_Engraving"

local function DB()
	local db = Core.db()
	return db and db.minimap
end

if not Minimap then return end

local btn = CreateFrame("Button", "DisenchantFlipsMinimapButton", Minimap)
btn:SetSize(31, 31)
btn:SetFrameStrata("MEDIUM")
btn:SetFrameLevel(8)
btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
btn:RegisterForDrag("LeftButton")
btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
do
	local bg = btn:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	bg:SetSize(24, 24)
	bg:SetPoint("CENTER", btn, "CENTER")
	local icon = btn:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(MM.ICON)
	icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
	icon:SetSize(18, 18)
	icon:SetPoint("CENTER", btn, "CENTER")
	local border = btn:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(50, 50)
	border:SetPoint("TOPLEFT", btn, "TOPLEFT")
	btn.icon, btn.border, btn.bg = icon, border, bg
end
btn:Hide()
MM.button = btn

-- on the edge of the minimap at its angle
function MM.place()
	local m = DB()
	if not m then return end
	local a = math.rad(tonumber(m.angle) or 225)
	local w = Minimap.GetWidth and Minimap:GetWidth()
	local r = ((type(w) == "number" and w > 0) and w or 140) / 2 + 10
	btn:ClearAllPoints()
	btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

-- shown or hidden as the setting says
function MM.refresh()
	local m = DB()
	if not m then return end
	MM.place()
	btn:SetShown(m.show and true or false)
end

btn:SetScript("OnClick", function(_, mouse)
	if mouse == "RightButton" then
		DF.Options.open()
	else
		DF.Window.toggle()
	end
end)
btn:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:SetText("Disenchant Flips", 1, 1, 1)
	GameTooltip:AddLine("Left-click: the Disenchant Flips window.", 0.9, 0.9, 0.9)
	GameTooltip:AddLine("Right-click: options.", 0.9, 0.9, 0.9)
	GameTooltip:AddLine("Drag: move it along the edge of the minimap.", 0.6, 0.6, 0.6)
	GameTooltip:Show()
end)
btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- dragging: the angle follows the cursor around the minimap's centre
btn:SetScript("OnDragStart", function(self)
	self:SetScript("OnUpdate", function()
		local m = DB()
		local mx, my = Minimap:GetCenter()
		local cx, cy = GetCursorPosition()
		if not (m and mx and my and cx and cy) then return end
		local s = (Minimap.GetEffectiveScale and Minimap:GetEffectiveScale()) or 1
		m.angle = math.deg(math.atan2(cy / s - my, cx / s - mx)) % 360
		MM.place()
	end)
end)
btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)

Core.onSet(function(key) if key == "minimap" then MM.refresh() end end)
Core.on("PLAYER_LOGIN", MM.refresh)
Core.on("PLAYER_ENTERING_WORLD", MM.refresh)

-- /df minimap [on | off]
Core.command("minimap", function(rest)
	local a = (rest or ""):lower():match("^%s*(%S*)")
	local m = DB()
	local on
	if a == "" then on = not m.show
	elseif a == "on" or a == "show" then on = true
	elseif a == "off" or a == "hide" then on = false
	else Print("/df minimap on|off (now %s)", m.show and "shown" or "hidden") return end
	Core.set("minimap", on)
	Print(on and "The minimap button is shown: left-click for the window, right-click for the options, drag it along the edge to move it."
		or "The minimap button is hidden. /df minimap on, or the window or the options, shows it again.")
end, "/df minimap on|off: the minimap button")
