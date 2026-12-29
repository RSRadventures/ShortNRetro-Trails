-- Reward Picker: which quest reward suits your class and spec best.
local _, ns = ...

local Rewards = {}
ns.Rewards = Rewards

-- How much one point of each stat is worth. Our own rough weights, not simulations.
--   ap attack power, sp spell damage and healing, dps weapon damage per second
local function W(str, agi, sta, int, spi, ap, sp, dps, armor)
    return { str = str, agi = agi, sta = sta, int = int, spi = spi, ap = ap, sp = sp, heal = sp, crit = 8,
        hit = 10, def = 0.2, dps = dps, armor = armor or 0.01 }
end
local MELEE, TANK = W(2, 1.2, 1, 0, 0.3, 1, 0, 6), W(1.2, 1, 2, 0, 0.2, 0.4, 0, 3, 0.08)
local CASTER, HEALER = W(0, 0, 0.7, 1.2, 0.6, 0, 1.5, 0.2), W(0, 0, 0.6, 1.4, 1.2, 0, 1.3, 0.2)
local ROLES = {
    WARRIOR = { { "Damage", MELEE }, { "Tank", TANK } },
    PALADIN = { { "Retribution", W(2, 0.6, 1, 0.5, 0.3, 1, 0.4, 6) }, { "Healing", HEALER }, { "Tank", TANK } },
    HUNTER = { { "Ranged damage", W(0.1, 2, 0.8, 0.6, 0.4, 1, 0, 5) } },
    ROGUE = { { "Damage", W(1, 2, 0.9, 0, 0.3, 1, 0, 6) } },
    PRIEST = { { "Shadow", CASTER }, { "Healing", HEALER } },
    SHAMAN = { { "Enhancement", W(2, 1.2, 1, 0.6, 0.4, 1, 0.3, 6) }, { "Elemental", CASTER }, { "Healing", HEALER } },
    MAGE = { { "Spell damage", CASTER } },
    WARLOCK = { { "Spell damage", W(0, 0, 1, 1.2, 0.5, 0, 1.5, 0.2) } },
    DRUID = { { "Feral", W(2, 1.4, 1, 0.3, 0.4, 1, 0, 0.5, 0.03) }, { "Balance", CASTER }, { "Healing", HEALER } },
}
-- which role goes with the talent tree you have most points in (left to right)
local BY_TREE = {
    WARRIOR = { 1, 1, 2 }, PALADIN = { 2, 3, 1 }, HUNTER = { 1, 1, 1 }, ROGUE = { 1, 1, 1 },
    PRIEST = { 2, 2, 1 }, SHAMAN = { 2, 1, 3 }, MAGE = { 1, 1, 1 }, WARLOCK = { 1, 1, 1 }, DRUID = { 2, 1, 3 },
}
local STATS = {
    ITEM_MOD_STRENGTH_SHORT = "str", ITEM_MOD_AGILITY_SHORT = "agi", ITEM_MOD_STAMINA_SHORT = "sta",
    ITEM_MOD_INTELLECT_SHORT = "int", ITEM_MOD_SPIRIT_SHORT = "spi", ITEM_MOD_ATTACK_POWER_SHORT = "ap",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "ap", ITEM_MOD_SPELL_POWER_SHORT = "sp",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "sp", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "heal",
    ITEM_MOD_CRIT_RATING_SHORT = "crit", ITEM_MOD_HIT_RATING_SHORT = "hit",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "def", ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "dps",
    RESISTANCE0_NAME = "armor",
}
local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16, 17 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
}

local panel

local function Class()
    local _, class = UnitClass("player")
    return class
end

-- Your choice if you made one, else your main talent tree, else the class's usual leveling role.
function Rewards.Role()
    local roles = ROLES[Class()]
    if not roles then return nil end
    local chosen = (RetroTrailsDB.roles or {})[(UnitName("player") or "") .. Class()]
    if chosen and roles[chosen] then return roles[chosen], chosen end
    local index = 1
    local ok, tree = pcall(function() return ns.Talents.Read() end)
    if ok and tree then
        local spent, most = { 0, 0, 0 }, 0
        for _, id in ipairs(tree.order) do
            local node = tree.nodes[id]
            local t = math.min(node.tree, 3)
            spent[t] = spent[t] + node.rank
        end
        for t = 1, 3 do
            if spent[t] > most then most, index = spent[t], BY_TREE[Class()][t] end
        end
    end
    return roles[index], index
end

function Rewards.NextRole()
    local roles = ROLES[Class()]
    if not roles then return end
    local _, index = Rewards.Role()
    RetroTrailsDB.roles = RetroTrailsDB.roles or {}
    RetroTrailsDB.roles[(UnitName("player") or "") .. Class()] = index % #roles + 1
end

function Rewards.Score(link, weights)
    local get = (C_Item and C_Item.GetItemStats) or GetItemStats
    local stats = link and get and get(link)
    if not stats then return 0 end
    local total = 0
    for key, value in pairs(stats) do
        local short = STATS[key]
        if short then total = total + value * (weights[short] or 0) end
    end
    return total
end

local function EquipLoc(link)
    local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not get then return nil end
    local _, _, _, loc = get(link)
    return loc
end

-- How much better than what you wear now, or nil if it is not gear.
function Rewards.Gain(link, weights)
    local slots = SLOTS[EquipLoc(link) or ""]
    if not slots then return nil end
    local worn
    if #slots == 2 and slots[1] == 16 then          -- two-handers replace both hands
        worn = Rewards.Score(GetInventoryItemLink("player", 16), weights)
            + Rewards.Score(GetInventoryItemLink("player", 17), weights)
    else
        for _, slot in ipairs(slots) do
            local score = Rewards.Score(GetInventoryItemLink("player", slot), weights)
            worn = worn and math.min(worn, score) or score
        end
    end
    return Rewards.Score(link, weights) - worn
end

local ORDER = { { "str", "Strength" }, { "agi", "Agility" }, { "sta", "Stamina" }, { "int", "Intellect" },
    { "spi", "Spirit" }, { "ap", "Attack Power" }, { "sp", "Spell Damage" }, { "heal", "Healing" },
    { "crit", "Crit" }, { "hit", "Hit" }, { "def", "Defense" }, { "dps", "Weapon damage per second" },
    { "armor", "Armor" } }

local function AddStats(total, link, sign)
    local get = (C_Item and C_Item.GetItemStats) or GetItemStats
    local stats = link and get and get(link)
    for key, value in pairs(stats or {}) do
        local short = STATS[key]
        if short then total[short] = (total[short] or 0) + sign * value end
    end
end

-- What you gain and lose by swapping, in words.
function Rewards.Compare(link, weights)
    local slots = SLOTS[EquipLoc(link) or ""]
    if not slots then return nil end
    local worn = {}
    if #slots == 2 and slots[1] == 16 then
        worn = { GetInventoryItemLink("player", 16), GetInventoryItemLink("player", 17) }
    else
        local weakest, low                       -- rings and trinkets: the one you would replace
        for _, slot in ipairs(slots) do
            local mine = GetInventoryItemLink("player", slot)
            local score = Rewards.Score(mine, weights)
            if not low or score < low then weakest, low = mine, score end
        end
        worn = { weakest }
    end
    local diff = {}
    AddStats(diff, link, 1)
    for _, mine in pairs(worn) do AddStats(diff, mine, -1) end
    local lines, onlyArmor = {}, true
    for _, stat in ipairs(ORDER) do
        local value = diff[stat[1]]
        if value and math.abs(value) >= 0.05 then
            if stat[1] ~= "armor" then onlyArmor = false end
            local number = math.floor(math.abs(value) * 10 + 0.5) / 10
            lines[#lines + 1] = (value > 0 and "|cff40ff40+" or "|cffff6060-") .. number .. " " .. stat[2] .. "|r"
        end
    end
    if #lines == 0 then return nil end
    local heading = next(worn) and "Compared with what you wear:" or "You have nothing in that slot:"
    return heading .. "\n" .. table.concat(lines, "\n") .. (onlyArmor and "\n(Only armor differs.)" or "")
end

-- choices = { { name, link, usable, price } } -> index to take, and a sentence why
function Rewards.Pick(choices)
    local role = Rewards.Role()
    local best, bestGain
    for i, c in ipairs(choices) do
        local gain = role and c.usable and Rewards.Gain(c.link, role[2])
        if gain and gain > 0 and (not bestGain or gain > bestGain) then best, bestGain = i, gain end
    end
    if best then return best, "Biggest upgrade for " .. role[1] .. "." end
    local rich, price = nil, 0
    for i, c in ipairs(choices) do
        if (c.price or 0) > price then rich, price = i, c.price end
    end
    if rich then return rich, "No upgrade here. This one sells for the most." end
    return nil, "No clear upgrade here."
end

---------------------------------------------------------------------------
-- The note beside the quest window
---------------------------------------------------------------------------
local function Choices()
    local list = {}
    for i = 1, (GetNumQuestChoices and GetNumQuestChoices() or 0) do
        local name, _, _, _, usable = GetQuestItemInfo("choice", i)
        local link = GetQuestItemLink("choice", i)
        if not link then return nil end          -- still loading
        local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        local price = getInfo and select(11, getInfo(link))
        list[#list + 1] = { name = name, link = link, usable = usable ~= false, price = price }
    end
    return list
end

local function Panel()
    if panel then return panel end
    panel = CreateFrame("Frame", "RetroTrailsReward", UIParent, "BackdropTemplate")
    panel:SetSize(250, 116)
    panel:SetFrameStrata("DIALOG")
    panel:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    panel:SetBackdropColor(0.08, 0.05, 0.02, 0.97)
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -10)
    title:SetText("Trail pick")
    local function line(font, y)
        local s = panel:CreateFontString(nil, "OVERLAY", font)
        s:SetPoint("TOPLEFT", 10, y)
        s:SetWidth(230)
        s:SetJustifyH("LEFT")
        return s
    end
    panel.item = line("GameFontHighlight", -28)
    panel.why = line("GameFontHighlightSmall", -46)
    panel.role = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.role:SetSize(230, 22)
    panel.role:SetPoint("BOTTOM", 0, 8)
    panel.role:SetScript("OnClick", function() Rewards.NextRole() Rewards.Update() end)
    return panel
end

function Rewards.Update()
    if RetroTrailsDB.rewards == false then if panel then panel:Hide() end return end
    local choices = Choices()
    local role = Rewards.Role()
    if not (choices and role and #choices > 0) then if panel then panel:Hide() end return end
    local index, why = Rewards.Pick(choices)
    local p = Panel()
    p.item:SetText(index and choices[index].link or "Take what you like")
    local detail = index and Rewards.Compare(choices[index].link, role[2])
    p.why:SetText(detail and (why .. "\n\n" .. detail) or why)
    -- grow to fit the list
    local tall = p.why.GetStringHeight and p.why:GetStringHeight()
    p:SetHeight(math.max(116, (tall or 0) + 88))
    p.role:SetText("Judging for: " .. role[1])
    p:ClearAllPoints()
    if QuestFrame and QuestFrame:IsShown() then
        p:SetPoint("TOPLEFT", QuestFrame, "TOPRIGHT", 4, -20)
    else
        p:SetPoint("CENTER", 320, 80)
    end
    p:Show()
end

function Rewards.Toggle()
    RetroTrailsDB.rewards = RetroTrailsDB.rewards == false
    ns.Print("Reward picker: " .. (RetroTrailsDB.rewards and "on" or "off"))
    if not RetroTrailsDB.rewards and panel then panel:Hide() end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "QUEST_DETAIL", "QUEST_COMPLETE", "QUEST_ITEM_UPDATE", "QUEST_FINISHED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
    if event == "QUEST_FINISHED" then
        if panel then panel:Hide() end
    elseif RetroTrailsDB then
        C_Timer.After(0.1, Rewards.Update)
    end
end)
