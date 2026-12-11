-- Pugsmith scoring. Pure Lua: no WoW API calls, so tests can run it outside the game.
--
-- Every candidate gets a 0-100 score for each open role they ticked. The score starts
-- at 50 and each factor adds or takes points. Picks are made one slot at a time (tanks,
-- then healers, then DPS) and each pick joins a "virtual group", so later picks are
-- scored against the group you would actually have: a second cloth wearer loses points
-- once the first is picked, and a player who covers a gap gains them.
local _, ns = ...

local Score = {}
ns.Score = Score

local floor, min, max = math.floor, math.min, math.max

local SLOT_ORDER = { "TANK", "HEALER", "DAMAGER" }

-- Factor groups and the setting that scales each one (percent). "P" (penalties) is fixed.
local WEIGHT_KEY = {
	L = "weightLevel", A = "weightArmor", C = "weightClass", U = "weightUtility",
	W = "weightWait", S = "weightSocial", M = "weightListing",
}

local function Ordinal(n)
	local suffix = "th"
	local mod100 = n % 100
	if mod100 < 11 or mod100 > 13 then
		local mod10 = n % 10
		if mod10 == 1 then suffix = "st" elseif mod10 == 2 then suffix = "nd" elseif mod10 == 3 then suffix = "rd" end
	end
	return n .. suffix
end
Score.Ordinal = Ordinal

local function RoleOf(member, cfg)
	local r = member.role
	if r == "TANK" or r == "HEALER" or r == "DAMAGER" then return r end
	if member.isMe or (cfg and cfg.unknownAsDPS) then return "DAMAGER" end
	return nil
end
Score.RoleOf = RoleOf

-- Role targets for a group size.
function Score.Targets(size, cfg)
	cfg = cfg or {}
	if size <= 5 then
		return { TANK = 1, HEALER = 1, DAMAGER = max(0, size - 2) }
	end
	local t, h
	if size == 10 then
		t, h = cfg.raid10Tanks or 2, cfg.raid10Healers or 3
	elseif size == 20 then
		t, h = cfg.raid20Tanks or 3, cfg.raid20Healers or 5
	else
		t, h = max(1, floor(size / 8)), max(1, floor(size / 4 + 0.5))
	end
	t = min(t, size)
	h = min(h, size - t)
	return { TANK = t, HEALER = h, DAMAGER = size - t - h }
end

-- Open slots per role. Returns need table, ordered slot list, group size, open count.
function Score.Need(ctx)
	local cfg = ctx.cfg or {}
	local size = (ctx.activity and ctx.activity.maxPlayers) or 5
	if size < 2 then size = 5 end
	local targets = Score.Targets(size, cfg)
	local count = { TANK = 0, HEALER = 0, DAMAGER = 0 }
	for _, m in ipairs(ctx.party or {}) do
		local r = RoleOf(m, cfg)
		if r then count[r] = count[r] + 1 end
	end
	local need = {}
	local total = 0
	for _, r in ipairs(SLOT_ORDER) do
		need[r] = max(0, targets[r] - count[r])
		total = total + need[r]
	end
	local open = max(0, size - #(ctx.party or {}))
	-- More needs than free spots (members with unknown roles): trim DPS first.
	local trim = { "DAMAGER", "HEALER", "TANK" }
	local i = 1
	while total > open and i <= #trim do
		local r = trim[i]
		if need[r] > 0 then
			need[r] = need[r] - 1
			total = total - 1
		else
			i = i + 1
		end
	end
	local slots = {}
	for _, r in ipairs(SLOT_ORDER) do
		for _ = 1, need[r] do slots[#slots + 1] = r end
	end
	return need, slots, size, open
end

-- Level band to aim for: the dungeon's suggested range, else your party's average +-3.
function Score.Band(ctx)
	local a = ctx.activity
	if a and (a.minSugg or 0) > 0 then
		local hi = a.maxSugg
		if not hi or hi < a.minSugg then hi = a.minSugg + 5 end
		return a.minSugg, hi, true
	end
	local sum, n = 0, 0
	for _, m in ipairs(ctx.party or {}) do
		if m.level and m.level > 0 then sum, n = sum + m.level, n + 1 end
	end
	if n == 0 then return nil end
	local avg = floor(sum / n + 0.5)
	return avg - 3, avg + 3, false
end

-- Wait curve: ramps to 1 at 15 minutes, holds to 40, fades to 0.5 by 80 (AFK risk).
-- Returns the curve value and the plain ramp (used to soften level penalties).
function Score.WaitFrac(age)
	if not age or age <= 0 then return 0, 0 end
	local ramp = min(age / 900, 1)
	local f = ramp
	if age > 2400 then f = max(0.5, 1 - (age - 2400) / 4800) end
	return f, ramp
end

local function ArmorCount(group, armor)
	local n = 0
	for _, m in ipairs(group) do
		if ns.ArmorFor(m.class, m.level) == armor then n = n + 1 end
	end
	return n
end

local function ClassCount(group, class)
	local n = 0
	for _, m in ipairs(group) do
		if m.class == class then n = n + 1 end
	end
	return n
end

local function GroupUtility(group, cfg)
	local have = {}
	for _, m in ipairs(group) do
		for k in pairs(ns.UtilityFor(m.class, m.level, RoleOf(m, cfg))) do have[k] = true end
	end
	return have
end

-- Listing notes --------------------------------------------------------------------
-- The game can hand addons a listing's note as a protected string (it shows on screen
-- but reads as "|K...|k"). Such notes can be displayed, not searched.
function Score.NoteReadable(comment)
	return type(comment) == "string" and comment ~= "" and not comment:find("|K", 1, true)
end

-- Words that mean "I am reserving loot". Matched as whole words, any case. Plain "res"
-- is left out: it usually means resurrect or resistance ("can res", "fire res").
local RESERVE_WORDS = { "reserv%a*", "resvd?", "resd", "rsv%a*", "hr", "sr", "hardres%a*", "softres%a*" }

-- Returns the matched word when a note reserves loot, else nil.
function Score.ReserveIn(comment)
	if not Score.NoteReadable(comment) then return nil end
	local text = " " .. (comment:lower():gsub("%c", " ")) .. " "
	for _, w in ipairs(RESERVE_WORDS) do
		local init = 1
		while true do
			local s, e, word = text:find("[^%a](" .. w .. ")[^%a]", init)
			if not s then break end
			-- "1 hr" / "2hr" is a time, not a hard reserve.
			local before = text:sub(1, s):gsub("%s+$", "")
			if not (word == "hr" and before:find("%d$")) then return word end
			init = e
		end
	end
	return nil
end

local blockSource, blockList
local function BlockWords(cfg)
	local src = type(cfg.blockWords) == "string" and cfg.blockWords or ""
	if src ~= blockSource then
		blockSource, blockList = src, {}
		for w in src:gmatch("[^,]+") do
			w = w:gsub("^%s+", ""):gsub("%s+$", ""):lower()
			if w ~= "" then blockList[#blockList + 1] = w end
		end
	end
	return blockList
end

-- Returns the first of your blocked words found in a note, else nil.
function Score.BlockedWordIn(cfg, comment)
	if not Score.NoteReadable(comment) then return nil end
	local list = BlockWords(cfg or {})
	if #list == 0 then return nil end
	local text = comment:lower()
	for _, w in ipairs(list) do
		if text:find(w, 1, true) then return w end
	end
	return nil
end

-- Is this candidate excluded outright? Returns a reason or nil.
function Score.Excluded(ctx, c)
	if not c or not c.key then return "no name" end
	if ctx.hidden and ctx.hidden[c.key] then return "hidden" end
	if ctx.lists and ctx.lists[c.key] == "avoid" then return "avoid list" end
	if ctx.skipped and ctx.skipped[c.key] then return ctx.skipped[c.key] end
	for _, m in ipairs(ctx.party or {}) do
		if m.key and m.key == c.key then return m.pending and "invited, waiting for an answer" or "already in group" end
	end
	local a = ctx.activity
	if a and c.level and (a.minLevel or 0) > 0 and c.level < a.minLevel then
		return "below the dungeon's minimum level"
	end
	if c.ignored then return "on your ignore list" end
	-- A build only ever invites players who put themselves forward for that dungeon.
	if ctx.strict and a and a.id and not (c.activities and c.activities[a.id]) then
		return "not listed for this dungeon"
	end
	local cfg = ctx.cfg or {}
	local word = Score.BlockedWordIn(cfg, c.comment)
	if word then return ('note contains "%s"'):format(word) end
	if cfg.skipReserve then
		local res = Score.ReserveIn(c.comment)
		if res then return ('note reserves loot ("%s")'):format(res) end
	end
	return nil
end

-- Score candidate c for role against group (a list of members).
function Score.Rate(ctx, c, role, group)
	local cfg = ctx.cfg or {}
	local parts = {}
	local function add(g, pts, text)
		if pts ~= 0 then parts[#parts + 1] = { g = g, pts = pts, text = text } end
	end

	local L = c.level
	local armor = ns.ArmorFor(c.class, L)
	local armorN = armor and ArmorCount(group, armor) or 0
	local scarce = (role == "TANK" or role == "HEALER") or (armor ~= nil and armorN == 0)
	local waitF, ramp = Score.WaitFrac(c.age)

	-- L: level fit. Low level costs more than high level, and a long wait softens it
	-- when the player fills a gap (a missing role or armor type).
	local lo, hi, fromDungeon = Score.Band(ctx)
	if L and lo then
		local range = fromDungeon and (lo .. "-" .. hi) or "your group"
		if L < lo then
			local d = lo - L
			local pts = -min(5 * d, 30)
			local relief = ramp * (scarce and 0.6 or 0.2)
			pts = pts * (1 - relief)
			add("L", pts, ("Lv %d, %d below %s"):format(L, d, range))
		elseif L > hi then
			local d = L - hi
			add("L", -min(2 * d, 10), ("Lv %d, %d above %s"):format(L, d, range))
		else
			add("L", 8, fromDungeon and ("Lv %d fits %s"):format(L, range) or ("Lv %d near your level"):format(L))
		end
	end

	-- P: no-XP risk. Forever gives no XP for a dungeon mob when the highest party member
	-- is more than 12 levels above it. Only counts if the group doesn't already have such a player.
	if cfg.penaltyNoXP and not ctx.carry and L then
		local mobLow
		if ctx.activity and (ctx.activity.minSugg or 0) > 0 then
			mobLow = ctx.activity.minSugg
		else
			for _, m in ipairs(ctx.party or {}) do
				if m.level and m.level > 0 and (not mobLow or m.level < mobLow) then mobLow = m.level end
			end
		end
		if mobLow then
			local top = 0
			for _, m in ipairs(group or ctx.party or {}) do
				if m.level and m.level > top then top = m.level end
			end
			if L - mobLow > 12 and top - mobLow <= 12 then
				add("P", -15, ("Lv %d may cancel dungeon XP"):format(L))
			end
		end
	end

	-- A: armor mix in the group you'd have.
	if armor then
		local label = ns.ARMOR_LABEL[armor] or armor:lower()
		if armorN == 0 then
			add("A", 8, ("first %s wearer"):format(label))
		else
			add("A", -min(6 * armorN, 18), ("%s %s wearer"):format(Ordinal(armorN + 1), label))
		end
	end

	-- C: class mix.
	if c.class and ns.CLASSES[c.class] then
		local dup = ClassCount(group, c.class)
		local cname = c.className or (c.class:sub(1, 1) .. c.class:sub(2):lower())
		if dup == 0 then
			add("C", 3, "new class")
		else
			add("C", -min(6 * dup, 12), ("%s %s"):format(Ordinal(dup + 1), cname:lower()))
		end
		-- P: a role the class doesn't normally play.
		if cfg.penaltyOddRole and not ns.CLASSES[c.class].roles[role] then
			add("P", -8, ("%s rarely plays %s"):format(cname:lower(), (ns.ROLE_LABEL[role] or role):lower()))
		end
	end

	-- U: utility the group lacks.
	if c.class then
		local have = GroupUtility(group, cfg)
		local gains = {}
		for k in pairs(ns.UtilityFor(c.class, L, role)) do
			if not have[k] and ns.UTIL[k] then gains[#gains + 1] = k end
		end
		table.sort(gains, function(a, b)
			local wa, wb = ns.UTIL[a][1], ns.UTIL[b][1]
			if wa ~= wb then return wa > wb end
			return a < b
		end)
		local pts = 0
		local names = {}
		for _, k in ipairs(gains) do
			pts = pts + ns.UTIL[k][1]
			if #names < 2 then names[#names + 1] = ns.UTIL[k][2] end
		end
		if pts > 0 then add("U", min(pts, 12), "brings " .. table.concat(names, ", ")) end
	end

	-- P: loot competition with you (same armor type and main stat).
	local me = ctx.me
	if cfg.penaltyLoot and me and me.class and armor then
		local myArmor = ns.ArmorFor(me.class, me.level)
		local myStat = ns.StatFor(me.class, RoleOf(me, cfg) or "DAMAGER")
		if armor == myArmor and myStat and ns.StatFor(c.class, role) == myStat then
			add("P", -5, ("wants your %s gear"):format(ns.ARMOR_LABEL[armor] or armor:lower()))
		end
	end

	-- W: wait time, worth more when they fill a gap.
	if waitF > 0 then
		local pts = 8 * waitF * (scarce and 1.5 or 1)
		if pts >= 0.5 then add("W", pts, ("waiting %dm"):format(floor((c.age or 0) / 60))) end
	end

	-- S: social.
	if c.zone and me and me.zone and c.zone == me.zone then add("S", 3, "in your zone") end
	if c.friend then add("S", 6, "friend or guildmate") end
	if ctx.lists and ctx.lists[c.key] == "like" then add("S", 8, "on your liked list") end
	if ctx.history and ctx.history[c.key] then add("S", 2, "grouped before") end

	-- P: leaver flag from the listing.
	if cfg.penaltyLeaver and c.leaver then add("P", -8, "flagged as a leaver") end

	-- P: the note reserves loot.
	if cfg.penaltyReserve and Score.ReserveIn(c.comment) then add("P", -15, "note reserves loot") end

	-- M: what they listed for.
	local a = ctx.activity
	if a and a.id then
		local short = a.short or a.name
		if c.activities and c.activities[a.id] then
			add("M", 5, "listed for " .. (short or "your dungeon"))
		else
			local mentioned = false
			if short and short ~= "" and Score.NoteReadable(c.comment) then
				local s = short:lower():gsub("(%p)", "%%%1")
				local text = " " .. c.comment:lower() .. " "
				mentioned = text:find("[^%w]" .. s .. "[^%w]") ~= nil
			end
			if mentioned then
				add("M", 3, "mentions " .. short)
			elseif (c.nActivities or 0) > 0 then
				add("M", -4, "listed for other dungeons")
			end
		end
	end

	-- Apply weights and total.
	local sum = 0
	for _, p in ipairs(parts) do
		local key = WEIGHT_KEY[p.g]
		local w = key and ((cfg[key] or 100) / 100) or 1
		p.pts = p.pts * w
		sum = sum + p.pts
	end
	local total = ns.Clamp(floor(50 + sum + 0.5), 0, 100)
	return { total = total, parts = parts, role = role }
end

-- Short reason: the two biggest plus factors and the worst minus factor.
function Score.Reason(rating)
	if not rating then return "" end
	local plus, minus = {}, nil
	for _, p in ipairs(rating.parts) do
		if p.pts >= 1 then
			plus[#plus + 1] = p
		elseif p.pts <= -3 and (not minus or p.pts < minus.pts) then
			minus = p
		end
	end
	table.sort(plus, function(a, b)
		if a.pts ~= b.pts then return a.pts > b.pts end
		return a.text < b.text
	end)
	local out = {}
	for i = 1, min(2, #plus) do out[#out + 1] = plus[i].text end
	if minus then out[#out + 1] = minus.text end
	return table.concat(out, " · ")
end

local function Better(r1, c1, r2, c2)
	if not r2 then return true end
	if r1.total ~= r2.total then return r1.total > r2.total end
	local a1, a2 = c1.age or 0, c2.age or 0
	if a1 ~= a2 then return a1 > a2 end
	return (c1.key or "") < (c2.key or "")
end

local function Member(c, role)
	return { name = c.name, key = c.key, class = c.class, level = c.level, role = role }
end

-- Picks one player per open slot. Returns picks (list of {role, cand, rating, alt,
-- altRating}), need table, group size.
-- Role orders to try. The first is the normal one; the rest are only used when it
-- leaves a slot empty (see Score.Pick).
local FILL_ORDERS = {
	{ "TANK", "HEALER", "DAMAGER" }, { "HEALER", "TANK", "DAMAGER" },
	{ "TANK", "DAMAGER", "HEALER" }, { "HEALER", "DAMAGER", "TANK" },
	{ "DAMAGER", "TANK", "HEALER" }, { "DAMAGER", "HEALER", "TANK" },
}

-- Fills the needed slots role by role in the given order. Returns picks (always listed
-- tanks, healers, DPS) and how many slots got a player.
local function Fill(ctx, cands, need, order, excluded)
	local group = {}
	for _, m in ipairs(ctx.party or {}) do group[#group + 1] = m end
	local taken = {}
	local byRole = { TANK = {}, HEALER = {}, DAMAGER = {} }
	local filled = 0
	for _, role in ipairs(order) do
		for _ = 1, need[role] or 0 do
			local best, bestR, alt, altR
			for _, c in ipairs(cands) do
				if not excluded[c] and not taken[c.key] and c.roles and c.roles[role] then
					local r = Score.Rate(ctx, c, role, group)
					if Better(r, c, bestR, best) then
						alt, altR = best, bestR
						best, bestR = c, r
					elseif Better(r, c, altR, alt) then
						alt, altR = c, r
					end
				end
			end
			if best then
				taken[best.key] = true
				group[#group + 1] = Member(best, role)
				filled = filled + 1
			end
			local list = byRole[role]
			list[#list + 1] = { role = role, cand = best, rating = bestR, alt = alt, altRating = altR }
		end
	end
	local picks = {}
	for _, role in ipairs(SLOT_ORDER) do
		for _, p in ipairs(byRole[role]) do picks[#picks + 1] = p end
	end
	return picks, filled
end

function Score.Pick(ctx, cands)
	local need, slots, size = Score.Need(ctx)
	local excluded = {}
	for _, c in ipairs(cands) do
		excluded[c] = Score.Excluded(ctx, c) ~= nil
	end
	local picks, filled = Fill(ctx, cands, need, FILL_ORDERS[1], excluded)
	-- A player who ticked two roles can be taken for the first and leave the second
	-- empty (a tank/healer picked as tank while another tank is listed). When a slot is
	-- left empty, try the other orders and keep the one that fills the most slots.
	if filled < #slots then
		for i = 2, #FILL_ORDERS do
			local p2, f2 = Fill(ctx, cands, need, FILL_ORDERS[i], excluded)
			if f2 > filled then picks, filled = p2, f2 end
		end
	end
	return picks, need, size
end

-- Best score per candidate over the open roles they ticked, against your real party.
-- Returns map candidate.id -> rating (rating.role is the role it was scored for).
function Score.RateAll(ctx, cands, need)
	local out = {}
	local group = ctx.party or {}
	for _, c in ipairs(cands) do
		if c.id and not Score.Excluded(ctx, c) and c.roles then
			local best
			for _, role in ipairs(SLOT_ORDER) do
				if c.roles[role] and (need[role] or 0) > 0 then
					local r = Score.Rate(ctx, c, role, group)
					if not best or r.total > best.total then best = r end
				end
			end
			if best then out[c.id] = best end
		end
	end
	return out
end

-- Full run: picks plus per-row ratings. Returns a result table for the UI.
function Score.Run(ctx, cands)
	local picks, need, size = Score.Pick(ctx, cands)
	local byId = Score.RateAll(ctx, cands, need)
	local pickRank = {}
	local roleCount = {}
	for _, p in ipairs(picks) do
		if p.cand then
			roleCount[p.role] = (roleCount[p.role] or 0) + 1
			pickRank[p.cand.id] = { role = p.role, n = roleCount[p.role] }
			-- Row badge and tooltip show the same score and role as the panel.
			if p.cand.id and p.rating then byId[p.cand.id] = p.rating end
		end
	end
	return { picks = picks, need = need, size = size, byId = byId, pickRank = pickRank }
end

-- Number formatting helper for tooltips.
function Score.FormatPts(p)
	local v = floor(p + (p >= 0 and 0.5 or -0.5))
	if v > 0 then return "+" .. v end
	return tostring(v)
end

