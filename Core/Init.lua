-- Pugsmith: shared namespace, defaults and small helpers.
local addonName, ns = ...
ns.NAME = addonName or "Pugsmith"
ns.VERSION = "1.5.0"

-- Roles use the game's own tokens.
ns.ROLES = { "TANK", "HEALER", "DAMAGER" }
ns.ROLE_LABEL = { TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }
ns.ROLE_ATLAS_LARGE = {
	TANK = "groupfinder-icon-role-large-tank",
	HEALER = "groupfinder-icon-role-large-heal",
	DAMAGER = "groupfinder-icon-role-large-dps",
}
ns.ROLE_ATLAS = {
	TANK = "groupfinder-icon-role-micro-tank",
	HEALER = "groupfinder-icon-role-micro-heal",
	DAMAGER = "groupfinder-icon-role-micro-dps",
}

-- Account-wide settings. Weights are percentages applied to each group of factors.
ns.DEFAULTS = {
	showPanel = true,
	showBadges = true,
	showMinimap = true,
	minimapAngle = 215,
	weightLevel = 100,
	weightArmor = 100,
	weightClass = 100,
	weightUtility = 100,
	weightWait = 100,
	weightSocial = 100,
	weightListing = 100,
	penaltyLoot = true,
	penaltyNoXP = true,
	penaltyLeaver = true,
	penaltyOddRole = true,
	unknownAsDPS = true,
	raid10Tanks = 2,
	raid10Healers = 3,
	raid20Tanks = 3,
	raid20Healers = 5,
	autoWhisper = false, -- Make group: also whisper each player it invites
	coreFirst = true,       -- Make group: tank and healer first, DPS once one of them joins
	confirmInvites = false, -- Make group: preview each batch and wait for a click
	replacePrompt = true,   -- offer a refill when someone leaves a group it built
	flashTaskbar = true,    -- flash the game's taskbar icon when it needs you
	announceFull = true,    -- post the line-up to party chat when the group is full
	showNotes = true,       -- show listing notes on picks
	penaltyReserve = true,  -- mark down notes that reserve loot
	skipReserve = false,    -- never pick players whose note reserves loot
	blockWords = "",        -- comma-separated words; a note containing one is never picked
	whisper = "Hi! I'm putting together {dungeon} and need a {role}. Want an invite?",
}

ns.CHAR_DEFAULTS = {
	carry = false,
}

-- Fills missing keys of t from defaults (one level deep).
function ns.ApplyDefaults(t, defaults)
	for k, v in pairs(defaults) do
		if t[k] == nil then t[k] = v end
	end
	return t
end

-- Returns v unless it is a secret value (12.x clients), else nil.
function ns.S(v)
	local check = issecretvalue
	if check and v ~= nil then
		local ok, secret = pcall(check, v)
		if not ok or secret then return nil end
	end
	return v
end

-- Safe call: returns the first result or nil, never raises.
function ns.Try(f, ...)
	if type(f) ~= "function" then return nil end
	local ok, a, b, c = pcall(f, ...)
	if ok then return a, b, c end
	return nil
end

function ns.Print(msg)
	local frame = DEFAULT_CHAT_FRAME
	if frame and frame.AddMessage then
		frame:AddMessage("|cff66ccffPugsmith|r: " .. tostring(msg))
	end
end

-- Key for lists, history and invite tracking: the lower-cased name, plus the realm when
-- the player is from another realm (so two Bobs on different realms stay apart).
local myRealm
local function NormRealm(r)
	return (r:gsub("[%s%-']", "")):lower()
end

function ns.Key(name)
	if type(name) ~= "string" or name == "" then return nil end
	-- Two-part names arrive as "First Last" from the Group Finder and "First-Last" from
	-- the party: both must give the same key.
	name = name:gsub("%s+", "-")
	local base, realm = name:match("^([^%-]+)%-(.+)$")
	if not base then return name:lower() end
	if myRealm == nil and GetNormalizedRealmName then
		local r = GetNormalizedRealmName()
		if type(r) == "string" and r ~= "" then myRealm = NormRealm(r) end
	end
	realm = NormRealm(realm)
	if realm == "" or realm == myRealm then return base:lower() end
	return base:lower() .. "-" .. realm
end

function ns.Trim(s)
	if type(s) ~= "string" then return "" end
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function ns.Clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end
