-- Minimap button: left-click opens the Pugsmith window. Drag it around the minimap rim.
-- Pugsmith's own frame; the minimap itself is only used as an anchor.
local _, ns = ...

local MM = {}
ns.MinimapButton = MM

local ICON = "Interface\\Icons\\INV_Misc_GroupLooking"
local button

local function Place()
	if not (button and Minimap) then return end
	local angle = math.rad((ns.db and ns.db.settings.minimapAngle) or 215)
	local r = ((Minimap:GetWidth() or 140) / 2) + 5
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

local function DragUpdate()
	local mx, my = Minimap:GetCenter()
	local px, py = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale() or 1
	if not (mx and my and px and py) then return end
	ns.db.settings.minimapAngle = math.deg(math.atan2(py / scale - my, px / scale - mx))
	Place()
end

local function FillTooltip(tip)
	tip:AddLine("Pugsmith")
	local auto = ns.Auto
	if auto.active then
		local a = auto.activity
		tip:AddLine(("Building a group for %s."):format(a and (a.name or a.short) or "your dungeon"), 0.25, 1, 0.25, true)
		if auto.note then tip:AddLine(auto.note, 1, 0.82, 0, true) end
		tip:AddLine("Left-click: show or hide the window", 1, 1, 1)
		tip:AddLine("Right-click: search again", 1, 1, 1)
	else
		tip:AddLine("Left-click: show or hide the window", 1, 1, 1)
		tip:AddLine("Right-click: options", 1, 1, 1)
	end
	tip:AddLine("Drag: move around the minimap", 0.6, 0.6, 0.6)
end

local function Tooltip(self)
	if not GameTooltip then return end
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	FillTooltip(GameTooltip)
	GameTooltip:Show()
end

local function Click(mouse)
	if mouse == "RightButton" then
		if ns.Auto.active then ns.Auto.Press() else ns.Options.Open() end
	else
		ns.Window.Toggle()
	end
end

-- The standard minimap button library, when another addon has loaded it. Buttons made
-- through it are recognised by minimap button managers; ours is the fallback.
local libIcon, libTried
local function TryLib()
	if libTried then return libIcon ~= nil end
	libTried = true
	local stub = _G.LibStub
	if not stub then return false end
	local ok = pcall(function()
		local ldb = stub("LibDataBroker-1.1", true)
		local icon = stub("LibDBIcon-1.0", true)
		if not (ldb and icon) then return end
		local obj = ldb:NewDataObject("Pugsmith", {
			type = "launcher",
			text = "Pugsmith",
			icon = ICON,
			OnClick = function(_, mouse) Click(mouse) end,
			OnTooltipShow = function(tip) FillTooltip(tip) end,
		})
		if not obj then return end
		ns.db.minimap = ns.db.minimap or {}
		ns.db.minimap.hide = not ns.db.settings.showMinimap
		icon:Register("Pugsmith", obj, ns.db.minimap)
		libIcon = icon
	end)
	return ok and libIcon ~= nil
end

function MM.Create()
	if button or not Minimap then return button end
	button = CreateFrame("Button", "PugsmithMinimapButton", Minimap)
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")

	button.icon = button:CreateTexture(nil, "BACKGROUND")
	button.icon:SetSize(20, 20)
	button.icon:SetPoint("CENTER", 0, 0)
	button.icon:SetTexture(ICON)
	button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

	button.border = button:CreateTexture(nil, "OVERLAY")
	button.border:SetSize(53, 53)
	button.border:SetPoint("TOPLEFT", 0, 0)
	button.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	-- Gold glow while Make group is waiting for you to search again.
	button.glow = button:CreateTexture(nil, "OVERLAY")
	button.glow:SetAllPoints()
	button.glow:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	button.glow:SetBlendMode("ADD")
	button.glow:SetVertexColor(1, 0.82, 0)
	button.glow:Hide()

	button:SetScript("OnClick", function(_, mouse) Click(mouse) end)
	button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", DragUpdate) end)
	button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	button:SetScript("OnEnter", Tooltip)
	button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	Place()
	return button
end

-- Shows or hides the button per the setting, and updates the glow.
function MM.Refresh()
	if not ns.db then return end
	if TryLib() then
		local show = ns.db.settings.showMinimap and true or false
		ns.db.minimap.hide = not show
		pcall(show and libIcon.Show or libIcon.Hide, libIcon, "Pugsmith")
		return
	end
	if ns.db.settings.showMinimap then
		MM.Create()
		if button then
			button:Show()
			if ns.Auto.active and ns.Auto.needSearch then button.glow:Show() else button.glow:Hide() end
		end
	elseif button then
		button:Hide()
	end
end
