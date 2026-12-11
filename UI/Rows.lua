-- Row badges on Blizzard's Browse list, and a score breakdown under Blizzard's row tooltip.
-- Everything here is Pugsmith's own frames, parented to the rows; Blizzard's frames and
-- tables are only read, never changed.
local _, ns = ...

local Rows = {}
ns.Rows = Rows

local overlays = setmetatable({}, { __mode = "k" }) -- row -> overlay frame
local hookedRows = setmetatable({}, { __mode = "k" })
local tip

local function GetTip()
	if not tip then
		tip = CreateFrame("GameTooltip", "PugsmithRowTooltip", UIParent, "GameTooltipTemplate")
	end
	return tip
end

local function ShowRowTip(row)
	local res = ns.result
	if type(res) ~= "table" then return end
	local id = ns.S(row.resultID)
	local rating = id and res.byId[id]
	if not rating then return end
	local t = GetTip()
	t:SetOwner(row, "ANCHOR_NONE")
	t:ClearAllPoints()
	local blizz = _G.LFGBrowseSearchEntryTooltip
	if blizz and blizz.IsShown and blizz:IsShown() then
		t:SetPoint("TOPLEFT", blizz, "BOTTOMLEFT", 0, -2)
	else
		t:SetPoint("TOPLEFT", row, "TOPRIGHT", 8, 0)
	end
	local rank = res.pickRank[id]
	local head = ("Pugsmith: %d as %s"):format(rating.total, ns.ROLE_LABEL[rating.role] or rating.role)
	if rank then head = head .. (" (pick for %s)"):format(ns.ROLE_LABEL[rank.role] or rank.role) end
	t:AddLine(head, 0.4, 0.8, 1)
	ns.AddBreakdown(t, rating)
	t:Show()
end

local function HideRowTip()
	if tip then tip:Hide() end
end

local function HookRow(row)
	if hookedRows[row] or not row.HookScript then return end
	hookedRows[row] = true
	row:HookScript("OnEnter", function(self) pcall(ShowRowTip, self) end)
	row:HookScript("OnLeave", HideRowTip)
end

local function GetOverlay(row)
	local o = overlays[row]
	if o then return o end
	o = CreateFrame("Frame", nil, row)
	o:SetAllPoints(row)
	o:SetFrameLevel((row:GetFrameLevel() or 1) + 5)
	if o.EnableMouse then o:EnableMouse(false) end
	-- A thin gold bar down the left edge marks a pick.
	o.stripe = o:CreateTexture(nil, "OVERLAY")
	o.stripe:SetPoint("TOPLEFT", 3, -3)
	o.stripe:SetPoint("BOTTOMLEFT", 3, 1)
	o.stripe:SetWidth(3)
	o.stripe:SetColorTexture(1, 0.82, 0, 0.9)
	-- Badge in the top-right corner, above the role icons: "[role] Pick 82" or a plain score.
	o.text = o:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	o.text:SetPoint("TOPRIGHT", -8, -3)
	o.text:SetJustifyH("RIGHT")
	o.role = o:CreateTexture(nil, "OVERLAY")
	o.role:SetSize(12, 12)
	o.role:SetPoint("RIGHT", o.text, "LEFT", -2, 0)
	overlays[row] = o
	return o
end

local function Clear(row)
	local o = overlays[row]
	if o then o:Hide() end
end

-- Draws or clears the badge on one Blizzard row.
function Rows.Decorate(row)
	if not row then return end
	HookRow(row)
	local res = ns.result
	if ns.noRowHook or not (ns.db and ns.db.settings.showBadges) or type(res) ~= "table" then return Clear(row) end
	local id = ns.S(row.resultID)
	local rating = id and res.byId[id]
	if not rating then return Clear(row) end
	local o = GetOverlay(row)
	local rank = res.pickRank[id]
	if rank then
		o.stripe:Show()
		o.role:SetAtlas(ns.ROLE_ATLAS[rank.role], false)
		o.role:Show()
		local label = "Pick"
		if (res.need[rank.role] or 0) > 1 then label = label .. " " .. rank.n end
		o.text:SetText(("|cffffd100%s|r  |c%s%d|r"):format(label, ns.Panel.ScoreColor(rating.total), rating.total))
	else
		o.stripe:Hide()
		o.role:Hide()
		o.text:SetText(("|cff999999%d|r"):format(rating.total))
	end
	o:Show()
end

function Rows.OnRowUpdate(row)
	local ok, err = pcall(Rows.Decorate, row)
	if not ok then ns.Debug("row: " .. tostring(err)) end
end

-- Redraws badges on the rows currently on screen.
function Rows.RefreshVisible()
	local browse = _G.LFGBrowseFrame
	local box = browse and browse.ScrollBox
	if not (box and box.GetFrames) then return end
	local ok, frames = pcall(box.GetFrames, box)
	if not ok or type(frames) ~= "table" then return end
	for _, row in ipairs(frames) do
		if row.resultID ~= nil then Rows.OnRowUpdate(row) end
	end
end
