-- Trail Tactics: suggests the next spell. You still press the button yourself.
local _, ns = ...

local Tactics = {}
ns.Tactics = Tactics

-- Each list is read from the top; the first spell that makes sense is shown.
--   dot  = lasts this long on your target, so don't recast before then
--   buff = lasts this long on you        cd = its cooldown
--   hp   = only when your health is below this percent
--   thp  = only when the target's health is below this percent
--   combo = only with this many combo points     opener = only before a fight
local RULES = {
    HUNTER = {
        { "Aspect of the Hawk", "Keep your aspect up", buff = 1800 },
        { "Hunter's Mark", "Mark it before you start", dot = 120, opener = true },
        { "Serpent Sting", "Keep the poison ticking", dot = 15 },
        { "Arcane Shot", "Ready: instant damage", cd = 6 },
        { "Mongoose Bite", "It's on you: bite back", cd = 5, melee = true },
        { "Raptor Strike", "It's in melee", cd = 6, melee = true },
        { "Auto Shot", "Keep shooting" },
    },
    WARRIOR = {
        { "Charge", "Open with a charge", cd = 15, opener = true },
        { "Battle Shout", "Shout is down", buff = 120 },
        { "Execute", "Finish it off", thp = 20 },
        { "Victory Rush", "Free hit" },
        { "Overpower", "It dodged", cd = 5 },
        { "Mortal Strike", "Big hit ready", cd = 6 },
        { "Bloodthirst", "Big hit ready", cd = 6 },
        { "Rend", "Keep it bleeding", dot = 15 },
        { "Heroic Strike", "Spend your rage" },
        { "Attack", "Keep swinging" },
    },
    PALADIN = {
        { "Holy Light", "Heal yourself", hp = 35 },
        { "Devotion Aura", "Turn your aura on", buff = 3600 },
        { "Blessing of Might", "Bless yourself", buff = 300 },
        { "Seal of Righteousness", "Put your seal up", buff = 30 },
        { "Hammer of Wrath", "Finish it off", thp = 20 },
        { "Judgement", "Judge your seal", cd = 10 },
        { "Attack", "Keep swinging" },
    },
    ROGUE = {
        { "Riposte", "You parried", cd = 6 },
        { "Slice and Dice", "Swing faster", buff = 12, combo = 2 },
        { "Eviscerate", "Spend your combo points", combo = 4 },
        { "Sinister Strike", "Build combo points" },
        { "Attack", "Wait for energy" },
    },
    PRIEST = {
        { "Power Word: Fortitude", "Buff yourself", buff = 1800 },
        { "Lesser Heal", "Heal yourself", hp = 40 },
        { "Power Word: Shield", "Shield up", hp = 75, cd = 15 },
        { "Shadow Word: Pain", "Damage over time", dot = 18 },
        { "Mind Blast", "Ready: big hit", cd = 8 },
        { "Smite", "Filler" },
        { "Shoot", "Save mana: use your wand" },
    },
    SHAMAN = {
        { "Healing Wave", "Heal yourself", hp = 40 },
        { "Lightning Shield", "Shield is down", buff = 600 },
        { "Rockbiter Weapon", "Imbue your weapon", buff = 300 },
        { "Stormstrike", "Ready: big hit", cd = 20 },
        { "Flame Shock", "Keep it burning", dot = 12, cd = 6 },
        { "Earth Shock", "Instant damage", cd = 6 },
        { "Lightning Bolt", "Filler" },
        { "Attack", "Keep swinging" },
    },
    MAGE = {
        { "Arcane Intellect", "Buff yourself", buff = 1800 },
        { "Frost Armor", "Armor is down", buff = 1800 },
        { "Fire Blast", "Ready: instant damage", cd = 8 },
        { "Frostbolt", "Slow and damage" },
        { "Fireball", "Filler" },
        { "Shoot", "Save mana: use your wand" },
    },
    WARLOCK = {
        { "Demon Armor", "Armor is down", buff = 1800 },
        { "Demon Skin", "Armor is down", buff = 1800 },
        { "Drain Life", "Drain health back", hp = 50 },
        { "Corruption", "Damage over time", dot = 12 },
        { "Curse of Agony", "Curse it", dot = 24 },
        { "Immolate", "Set it on fire", dot = 15 },
        { "Shadow Bolt", "Filler" },
        { "Shoot", "Save mana: use your wand" },
    },
    DRUID = {
        { "Mark of the Wild", "Buff yourself", buff = 1800 },
        { "Healing Touch", "Heal yourself", hp = 35 },
        { "Rejuvenation", "Heal over time", hp = 70, buff = 12 },
        { "Ferocious Bite", "Spend your combo points", combo = 4 },
        { "Claw", "Build combo points" },
        { "Maul", "Spend your rage" },
        { "Moonfire", "Keep Moonfire on it", dot = 9 },
        { "Wrath", "Filler" },
        { "Attack", "Keep swinging" },
    },
}

local RACIALS = {
    Orc = { "Blood Fury", "Racial: hit harder", cd = 120, combat = true },
    Troll = { "Berserking", "Racial: go faster", cd = 180, combat = true },
    Tauren = { "War Stomp", "Racial: stun them", cd = 120, hp = 60, combat = true },
    Dwarf = { "Stoneform", "Racial: toughen up", cd = 180, hp = 50, combat = true },
    Scourge = { "Cannibalize", "Racial: eat to heal", cd = 120, hp = 60, after = true },
}
Tactics.rules = RULES

local last = {}          -- spell name -> when you last cast it
local onTarget = {}      -- same, forgotten when you change target
local frame

local function Plain(v) return not (issecretvalue and issecretvalue(v)) end

-- A game function's answer, or nil if it fails or is hidden from addons.
local function Ask(fn, ...)
    if not fn then return nil end
    local ok, a = pcall(fn, ...)
    if ok and Plain(a) then return a end
end

local function Known(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = Ask(C_Spell.GetSpellInfo, name)
        return info and info.iconID or nil
    end
    if GetSpellInfo then
        local ok, _, _, icon = pcall(GetSpellInfo, name)
        return ok and icon or nil
    end
end

local function Percent(unit)
    local health, max = Ask(UnitHealth, unit), Ask(UnitHealthMax, unit)
    if health and max and max > 0 then return health / max * 100 end
end

local function Ready(name, rule, now)
    if rule.cd and last[name] and now - last[name] < rule.cd then return false end
    local info = C_Spell and Ask(C_Spell.GetSpellCooldown, name)
    if info and info.startTime and info.duration and Plain(info.startTime) and Plain(info.duration) then
        -- ignore the short global cooldown every spell shares
        if info.duration > 1.5 and info.startTime + info.duration > now then return false end
    end
    return true
end

local function HasBuff(name)
    local find = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    return find and Ask(find, "player", name, "HELPFUL") ~= nil
end

-- true, false, or nil when the game will not say
local function InRange(name)
    local check = (C_Spell and C_Spell.IsSpellInRange) or IsSpellInRange
    local answer = check and Ask(check, name, "target")
    if answer == true or answer == 1 then return true end
    if answer == false or answer == 0 then return false end
end

-- Hunters only fight hand to hand when the game confirms it, or the enemy is on
-- you and too close to shoot.
local function Close(name)
    local melee = InRange(name)
    if melee ~= nil then return melee end
    local onMe = UnitExists("targettarget") and UnitIsUnit("targettarget", "player")
    return onMe and InRange("Auto Shot") ~= true or false
end

local function Fits(rule, now, fighting)
    local name = rule[1]
    if rule.melee and not Close(name) then return false end
    if rule.opener and fighting then return false end
    if (rule.combat and not fighting) or (rule.after and fighting) then return false end
    if rule.hp then
        local mine = Percent("player")
        if not mine or mine >= rule.hp then return false end
    end
    if rule.thp then
        local theirs = Percent("target")
        if not theirs or theirs >= rule.thp then return false end
    end
    if rule.combo then
        local points = Ask(GetComboPoints, "player", "target")
        if not points or points < rule.combo then return false end
    end
    if rule.dot and onTarget[name] and now - onTarget[name] < rule.dot then return false end
    if rule.buff and ((last[name] and now - last[name] < rule.buff) or HasBuff(name)) then return false end
    local usable = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
    if usable and Ask(usable, name) == false then return false end
    local inRange = (C_Spell and C_Spell.IsSpellInRange) or IsSpellInRange
    local range = inRange and Ask(inRange, name, "target")
    if range == false or range == 0 then return false end
    return Ready(name, rule, now)
end

-- Returns the spell name, its icon and the reason, or nil when there is no fight.
function Tactics.Suggest()
    if not UnitExists("target") or UnitIsDead("target") or not UnitCanAttack("player", "target") then return nil end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return nil end
    local _, class = UnitClass("player")
    local _, race = UnitRace("player")
    local now = GetTime()
    local fighting = UnitAffectingCombat("player") and true or false
    local racial = RACIALS[race]
    local list = {}
    if racial then list[1] = racial end
    for _, rule in ipairs(RULES[class] or {}) do list[#list + 1] = rule end
    for _, rule in ipairs(list) do
        local icon = Known(rule[1])
        if icon and Fits(rule, now, fighting) then return rule[1], icon, rule[2] end
    end
    -- nothing reaches: a hunter still wants the bow, not silence
    local bow = class == "HUNTER" and Known("Auto Shot")
    if bow then return "Auto Shot", bow, "Out of shooting range: adjust your distance" end
end

function Tactics.Cast(spellID)
    if not Plain(spellID) then return end
    local name = (C_Spell and Ask(C_Spell.GetSpellName, spellID)) or (GetSpellInfo and Ask(GetSpellInfo, spellID))
    if name then last[name], onTarget[name] = GetTime(), GetTime() end
end

function Tactics.NewTarget() onTarget = {} end

local function Enabled() return RetroTrailsDB.tactics ~= false end

local function Update()
    local name, icon, why
    if Enabled() then name, icon, why = Tactics.Suggest() end
    if not name then frame:Hide() return end
    frame.icon:SetTexture(icon)
    frame.name:SetText(name)
    frame.why:SetText(why)
    frame:Show()
end

function Tactics.Init()
    if frame then return end
    frame = CreateFrame("Frame", "RetroTrailsTactics", UIParent, "BackdropTemplate")
    frame:SetSize(58, 58)
    local pos = RetroTrailsDB.pos.Tactics
    if pos then
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("CENTER", 0, -170)
    end
    frame:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14 })
    frame:SetBackdropBorderColor(1, 0.82, 0.3, 1)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        RetroTrailsDB.pos.Tactics = { point, relative, x, y }
    end)
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetPoint("TOPLEFT", 4, -4)
    frame.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    frame.name = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.name:SetPoint("TOP", frame, "BOTTOM", 0, -2)
    frame.why = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.why:SetPoint("TOP", frame.name, "BOTTOM", 0, -2)
    frame:Hide()

    local ticker, since = CreateFrame("Frame", nil, UIParent), 0
    ticker:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < 0.15 then return end
        since = 0
        Update()
    end)
    Tactics.ticker = ticker
end

function Tactics.Toggle()
    RetroTrailsDB.tactics = not Enabled()
    ns.Print("Trail Tactics: " .. (Enabled() and "on. Target an enemy to see it." or "off"))
    if frame then Update() end
end
