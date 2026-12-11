-- Class facts used for scoring. Learn levels follow WoW Classic; Forever changes
-- noted where known (Kings and Fear Ward baseline at 20, shamans can tank).
-- None of the levels are checked in the Forever client: edit here if they differ.
local _, ns = ...

-- Armor worn below / from this level (Classic proficiency rule).
ns.ARMOR_SWITCH_LEVEL = 40

ns.ARMOR_LABEL = { CLOTH = "cloth", LEATHER = "leather", MAIL = "mail", PLATE = "plate" }

-- armor = { below switch level, from switch level }
-- stat = main stat per role, used for loot competition with you
-- roles = roles the class normally fills in Forever
-- util = group utility { key, level [, tankLevel] }
ns.CLASSES = {
	WARRIOR = {
		armor = { "MAIL", "PLATE" },
		stat = { TANK = "STR", DAMAGER = "STR" },
		roles = { TANK = true, DAMAGER = true },
		util = { { "interrupt", 38, 12 } }, -- Pummel 38; Shield Bash 12 for shield tanks
	},
	PALADIN = {
		armor = { "MAIL", "PLATE" },
		stat = { TANK = "STR", HEALER = "INT", DAMAGER = "STR" },
		roles = { TANK = true, HEALER = true, DAMAGER = true },
		util = { { "poison", 8 }, { "disease", 8 }, { "stun", 8 }, { "kings", 20 }, { "magic", 42 } },
	},
	HUNTER = {
		armor = { "LEATHER", "MAIL" },
		stat = { DAMAGER = "AGI" },
		roles = { DAMAGER = true },
		util = { { "cc", 20 } }, -- Freezing Trap
	},
	ROGUE = {
		armor = { "LEATHER", "LEATHER" },
		stat = { DAMAGER = "AGI" },
		roles = { DAMAGER = true },
		util = { { "cc", 10 }, { "interrupt", 12 } }, -- Sap, Kick
	},
	PRIEST = {
		armor = { "CLOTH", "CLOTH" },
		stat = { HEALER = "INT", DAMAGER = "INT" },
		roles = { HEALER = true, DAMAGER = true },
		util = { { "stamina", 1 }, { "disease", 14 }, { "magic", 18 }, { "fearward", 20 }, { "cc", 20 } },
	},
	SHAMAN = {
		armor = { "LEATHER", "MAIL" },
		stat = { TANK = "STR", HEALER = "INT", DAMAGER = "AGI" },
		roles = { TANK = true, HEALER = true, DAMAGER = true },
		util = { { "interrupt", 4 }, { "poison", 16 }, { "disease", 22 } }, -- Earth Shock, cures
	},
	MAGE = {
		armor = { "CLOTH", "CLOTH" },
		stat = { DAMAGER = "INT" },
		roles = { DAMAGER = true },
		util = { { "int", 1 }, { "cc", 8 }, { "curse", 18 }, { "interrupt", 24 } },
	},
	WARLOCK = {
		armor = { "CLOTH", "CLOTH" },
		stat = { TANK = "INT", DAMAGER = "INT" },
		roles = { DAMAGER = true },
		util = { { "healthstone", 10 }, { "battleres", 18 }, { "summon", 20 } }, -- Soulstone counts as res
	},
	DRUID = {
		armor = { "LEATHER", "LEATHER" },
		stat = { TANK = "AGI", HEALER = "INT", DAMAGER = "AGI" },
		roles = { TANK = true, HEALER = true, DAMAGER = true },
		util = { { "wild", 1 }, { "poison", 14 }, { "cc", 18 }, { "battleres", 20 }, { "curse", 24 } },
	},
}

-- Utility a group wants once. Points when the group gains it; label for reasons.
ns.UTIL = {
	curse = { 4, "curse removal" },
	magic = { 4, "magic dispel" },
	poison = { 3, "poison cure" },
	disease = { 2, "disease cure" },
	cc = { 4, "crowd control" },
	interrupt = { 3, "interrupt" },
	stun = { 1, "stun" },
	stamina = { 3, "Fortitude" },
	wild = { 3, "Mark of the Wild" },
	int = { 2, "Arcane Intellect" },
	kings = { 3, "Kings" },
	fearward = { 1, "Fear Ward" },
	summon = { 3, "summons" },
	healthstone = { 2, "healthstones" },
	battleres = { 3, "battle res" },
}

-- Armor type a class wears at a level (nil if class unknown).
function ns.ArmorFor(class, level)
	local info = ns.CLASSES[class]
	if not info then return nil end
	if (level or 0) >= ns.ARMOR_SWITCH_LEVEL then return info.armor[2] end
	return info.armor[1]
end

-- Main stat a class uses in a role (falls back to its DPS stat).
function ns.StatFor(class, role)
	local info = ns.CLASSES[class]
	if not info then return nil end
	return info.stat[role] or info.stat.DAMAGER
end

-- Set of utility keys a class brings at a level in a role.
function ns.UtilityFor(class, level, role)
	local out = {}
	local info = ns.CLASSES[class]
	if not info then return out end
	level = level or 0
	for _, u in ipairs(info.util) do
		local need = u[2]
		if role == "TANK" and u[3] then need = u[3] end
		if level >= need then out[u[1]] = true end
	end
	return out
end
