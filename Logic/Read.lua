-- Reads game state into the plain tables that Logic/Score.lua uses.
-- Every read is guarded: during chat-messaging lockdown the LFG result functions return
-- secret values, and any field that is secret is treated as missing.
local _, ns = ...

local Read = {}
ns.Read = Read

local S, Try = ns.S, ns.Try

-- Session memory: roles assumed for party members whose role the game doesn't show
-- (filled when you invite someone from a pick or from a listing they made).
ns.assumedRole = ns.assumedRole or {}
-- Last candidates seen, by key, to guess roles of players who join.
ns.lastSeen = ns.lastSeen or {}

function Read.InLockdown()
	if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
		local locked = Try(C_ChatInfo.InChatMessagingLockdown)
		return S(locked) == true
	end
	return false
end

function Read.CanInvite()
	if not IsInGroup or not IsInGroup() then return true end
	return (UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) or false
end

local function UnitInfo(unit)
	if not UnitExists or not S(UnitExists(unit)) then return nil end
	local name, realm = UnitName(unit)
	name, realm = S(name), S(realm)
	if not name then return nil end
	-- A member whose name hasn't loaded yet shows as "Unknown": they still fill a slot,
	-- but get no key, so they aren't tracked as a player (or later seen as a leaver).
	local unloaded = name == (UNKNOWNOBJECT or "Unknown")
	if realm and realm ~= "" then name = name .. "-" .. realm end
	local _, class = UnitClass(unit)
	local level = S(UnitLevel(unit))
	local role = UnitGroupRolesAssigned and S(UnitGroupRolesAssigned(unit)) or nil
	local key = (not unloaded) and ns.Key(name) or nil
	if role ~= "TANK" and role ~= "HEALER" and role ~= "DAMAGER" then
		role = key and ns.assumedRole[key] or nil
	end
	return {
		name = name,
		key = key,
		class = S(class),
		level = (type(level) == "number" and level > 0) and level or nil,
		role = role,
	}
end

-- Your party, yourself first. Each member: name, key, class, level, role.
function Read.Party()
	local party = {}
	local me = UnitInfo("player")
	if me then
		-- With no role set, Score counts you as DPS.
		me.isMe = true
		-- Role you set in the Pugsmith window, when the game hasn't assigned one.
		if not me.role and ns.charDB and ns.charDB.myRole then me.role = ns.charDB.myRole end
		party[1] = me
	end
	local inRaid = IsInRaid and IsInRaid()
	local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
	if inRaid then
		for i = 1, n do
			local unit = "raid" .. i
			if not (UnitIsUnit and UnitIsUnit(unit, "player")) then
				local m = UnitInfo(unit)
				if m then party[#party + 1] = m end
			end
		end
	else
		for i = 1, 4 do
			local m = UnitInfo("party" .. i)
			if m then party[#party + 1] = m end
		end
	end
	return party, me
end

local function ActivityFromID(id)
	if not id or not C_LFGList or not C_LFGList.GetActivityInfoTable then return nil end
	local info = Try(C_LFGList.GetActivityInfoTable, id)
	if type(info) ~= "table" then return nil end
	local name = S(info.fullName)
	local short = S(info.shortName)
	if short == "" then short = nil end
	return {
		id = id,
		categoryID = S(info.categoryID),
		name = name,
		short = short or name,
		minLevel = S(info.minLevel) or 0,
		minSugg = S(info.minLevelSuggestion) or 0,
		maxSugg = S(info.maxLevelSuggestion) or 0,
		maxPlayers = S(info.maxNumPlayers) or 5,
	}
end
Read.ActivityFromID = ActivityFromID

-- Every activity the Group Finder offers this character: 5-player dungeons first, by
-- level, then larger ones. Cached once the game has the list.
local activityCache
function Read.Activities()
	if activityCache and #activityCache > 0 then return activityCache end
	local out, seen = {}, {}
	if C_LFGList and C_LFGList.GetAvailableCategories and C_LFGList.GetAvailableActivities then
		local cats = Try(C_LFGList.GetAvailableCategories)
		if type(cats) ~= "table" then cats = {} end
		for _, cat in ipairs(cats) do
			local ids = Try(C_LFGList.GetAvailableActivities, cat)
			if type(ids) == "table" then
				for _, id in ipairs(ids) do
					if not seen[id] then
						seen[id] = true
						local a = ActivityFromID(id)
						if a and type(a.name) == "string" and a.name ~= "" then
							a.categoryID = a.categoryID or cat
							out[#out + 1] = a
						end
					end
				end
			end
		end
	end
	table.sort(out, function(x, y)
		local rx, ry = (x.maxPlayers or 5) > 5, (y.maxPlayers or 5) > 5
		if rx ~= ry then return ry end
		local lx = (x.minSugg or 0) > 0 and x.minSugg or (x.minLevel or 0)
		local ly = (y.minSugg or 0) > 0 and y.minSugg or (y.minLevel or 0)
		if lx ~= ly then return lx < ly end
		if x.name ~= y.name then return x.name < y.name end
		return x.id < y.id
	end)
	activityCache = out
	return out
end

-- Which dungeon you're filling: your own listing, else a single activity picked in the
-- Browse filter, else none. Returns activity table (or nil) and where it came from.
function Read.Target()
	-- The dungeon picked in Pugsmith's own window wins while that window is in use.
	local picked = ns.Auto and ns.Auto.Target()
	if picked then return picked, "Pugsmith" end
	if C_LFGList and C_LFGList.HasActiveEntryInfo and Try(C_LFGList.HasActiveEntryInfo) then
		local entry = Try(C_LFGList.GetActiveEntryInfo)
		if type(entry) == "table" then
			local ids = S(entry.activityIDs)
			if type(ids) == "table" and #ids >= 1 then
				local a = ActivityFromID(S(ids[1]))
				if a then return a, "your listing" end
			end
		end
	end
	local browse = _G.LFGBrowseFrame
	local dd = browse and browse.ActivityDropdown
	local sel = dd and dd.selectedValues
	if type(sel) == "table" and #sel == 1 then
		local a = ActivityFromID(sel[1])
		if a then return a, "filter" end
	end
	return nil, nil
end

-- Solo listings from Blizzard's current filtered results.
function Read.Candidates()
	local out = {}
	if not C_LFGList or not C_LFGList.GetFilteredSearchResults then return out end
	local _, results = Try(C_LFGList.GetFilteredSearchResults)
	if (type(results) ~= "table" or #results == 0) and C_LFGList.GetSearchResults then
		local _, all = Try(C_LFGList.GetSearchResults)
		if type(all) == "table" then results = all end
	end
	if type(results) ~= "table" then return out end
	for _, rawID in ipairs(results) do
		local id = S(rawID)
		local info = id and Try(C_LFGList.GetSearchResultInfo, id)
		if type(info) == "table" and S(info.numMembers) == 1 and not S(info.isDelisted) and not S(info.hasSelf) then
			local p = Try(C_LFGList.GetSearchResultPlayerInfo, id, 1)
			if type(p) ~= "table" then p = {} end
			local name = S(p.name) or S(info.leaderName)
			local key = ns.Key(name)
			local rolesRaw = S(p.lfgRoles)
			local roles = {}
			if type(rolesRaw) == "table" then
				roles.TANK = S(rolesRaw.tank) == true
				roles.HEALER = S(rolesRaw.healer) == true
				roles.DAMAGER = S(rolesRaw.dps) == true
			end
			if not (roles.TANK or roles.HEALER or roles.DAMAGER) then
				local ar = S(p.assignedRole)
				if ar == "TANK" or ar == "HEALER" or ar == "DAMAGER" then roles[ar] = true end
			end
			local acts, nActs = {}, 0
			local ids = S(info.activityIDs)
			if type(ids) == "table" then
				for _, aid in ipairs(ids) do
					aid = S(aid)
					if aid then acts[aid] = true; nActs = nActs + 1 end
				end
			end
			local friends = (S(info.numCharFriends) or 0) + (S(info.numBNetFriends) or 0) + (S(info.numGuildMates) or 0)
			local level = S(p.level)
			if name and key then
				local c = {
					id = id,
					name = name,
					key = key,
					class = S(p.classFilename),
					className = S(p.className),
					level = (type(level) == "number" and level > 0) and level or nil,
					roles = roles,
					zone = S(p.areaName),
					age = S(info.age) or 0,
					comment = S(info.comment),
					activities = acts,
					nActivities = nActs,
					friend = friends > 0,
					leaver = S(p.isLeaver) == true,
					ignored = (C_FriendList and C_FriendList.IsIgnored and S(Try(C_FriendList.IsIgnored, name)) == true) or false,
				}
				out[#out + 1] = c
				ns.lastSeen[key] = c
			end
		end
	end
	return out
end

-- Builds the full context for scoring.
function Read.Context()
	local db = ns.db or {}
	local party, me = Read.Party()
	if me then
		me.zone = GetRealZoneText and S(GetRealZoneText()) or nil
	end
	local activity, source = Read.Target()
	-- Invites still waiting for an answer count as members, so their slots stay taken.
	if ns.Invites then
		for _, m in ipairs(ns.Invites.AsMembers(party)) do party[#party + 1] = m end
	end
	return {
		me = me,
		party = party,
		activity = activity,
		activitySource = source,
		cfg = db.settings or ns.DEFAULTS,
		carry = ns.charDB and ns.charDB.carry or false,
		lists = db.lists or {},
		history = db.history or {},
		hidden = ns.hidden or {},
		skipped = ns.Invites and ns.Invites.skipped or {},
		-- Building from the window: only players who listed for that dungeon.
		strict = source == "Pugsmith",
	}
end
