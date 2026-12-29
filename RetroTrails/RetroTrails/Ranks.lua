-- Rank Keeper: finds older ranks left on your action bars and swaps in your newest.
local _, ns = ...

local Ranks = {}
ns.Ranks = Ranks

local SLOTS = 180
local window

local function Me()
    return (UnitName("player") or "?") .. "-" .. ((GetRealmName and GetRealmName()) or "")
end

-- Lower ranks you chose to keep (healers often want a cheap small heal).
local function Kept()
    RetroTrailsDB.keepRanks = RetroTrailsDB.keepRanks or {}
    RetroTrailsDB.keepRanks[Me()] = RetroTrailsDB.keepRanks[Me()] or {}
    return RetroTrailsDB.keepRanks[Me()]
end

local function Number(text) return tonumber((text or ""):match("%d+")) end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id))
end

local function SpellRank(id)
    local sub = (C_Spell and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(id))
        or (GetSpellSubtext and GetSpellSubtext(id))
    return Number(sub)
end

-- spell name -> your highest rank of it, from the spellbook
local function Best()
    local best = {}
    local function note(name, sub, id)
        local rank = Number(sub) or (id and SpellRank(id))
        if name and id and rank and (not best[name] or rank > best[name].rank) then
            best[name] = { id = id, rank = rank }
        end
    end
    local book = C_SpellBook
    if book and book.GetNumSpellBookSkillLines then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        local spell = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell or 1
        for line = 1, book.GetNumSpellBookSkillLines() do
            local tab = book.GetSpellBookSkillLineInfo(line)
            for i = tab.itemIndexOffset + 1, tab.itemIndexOffset + tab.numSpellBookItems do
                local item = book.GetSpellBookItemInfo(i, bank)
                if item and item.itemType == spell then note(item.name, item.subName, item.spellID) end
            end
        end
    elseif GetNumSpellTabs then
        for t = 1, GetNumSpellTabs() do
            local _, _, offset, count = GetSpellTabInfo(t)
            for i = offset + 1, offset + count do
                local kind, id = GetSpellBookItemInfo(i, "spell")
                if kind == "SPELL" then
                    local name, sub = GetSpellBookItemName(i, "spell")
                    note(name, sub, id)
                end
            end
        end
    end
    return best
end

function Ranks.Outdated()
    local list = {}
    if not GetActionInfo then return list end
    local best, kept = Best(), Kept()
    for slot = 1, SLOTS do
        local kind, id = GetActionInfo(slot)
        if kind == "spell" and id and kept[slot] ~= id then
            local name, rank = SpellName(id), SpellRank(id)
            local top = name and rank and best[name]
            if top and top.rank > rank then
                list[#list + 1] = { slot = slot, name = name, id = id, rank = rank, new = top.id, newRank = top.rank }
            end
        end
    end
    return list
end

local function Busy()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("The game won't let action bars change in a fight. Try again after.")
        return true
    end
end

local function Swap(entry)
    local pickup = (C_Spell and C_Spell.PickupSpell) or PickupSpell
    if not (pickup and PlaceAction) then return end
    ClearCursor()
    pickup(entry.new)
    -- only place if the new spell really is on the cursor, or the old one would be lifted off
    if GetCursorInfo() then PlaceAction(entry.slot) end
    ClearCursor()
end

function Ranks.Render()
    if not (window and window:IsShown()) then return end
    window:Clear()
    local list = Ranks.Outdated()
    if #list == 0 then window:Line("Your action bars have your newest ranks.") return end
    window:Line("|cffaaaaaaClick a spell to swap it. Right-click to keep the old rank.|r")
    window:Line("|cff40ff40> Swap them all|r", 0, function()
        if Busy() then return end
        for _, entry in ipairs(list) do Swap(entry) end
        C_Timer.After(0.2, Ranks.Render)
    end)
    for _, e in ipairs(list) do
        window:Line(("%s  |cffff8060Rank %d|r to |cff40ff40Rank %d|r  |cff999999button %d|r")
            :format(e.name, e.rank, e.newRank, e.slot), 0, function(_, button)
                if button == "RightButton" then
                    Kept()[e.slot] = e.id
                elseif Busy() then
                    return
                else
                    Swap(e)
                end
                C_Timer.After(0.2, Ranks.Render)
            end)
    end
end

function Ranks.Show()
    if not window then window = ns.UI.MakeWindow("Ranks", "Spell Ranks", 340, 300, 200) end
    window:SetFrameStrata("DIALOG")
    window:Show()
    Ranks.Render()
end

local prompt

function Ranks.SwapAll()
    if Busy() then return end
    local list = Ranks.Outdated()
    for _, entry in ipairs(list) do Swap(entry) end
    ns.Print("Updated " .. #list .. " buttons to your newest ranks.")
    C_Timer.After(0.2, Ranks.Render)
end

local function Prompt()
    if prompt then return prompt end
    prompt = CreateFrame("Frame", "RetroTrailsRanksAsk", UIParent, "BackdropTemplate")
    prompt:SetSize(320, 104)
    prompt:SetPoint("TOP", 0, -260)
    prompt:SetFrameStrata("DIALOG")
    prompt:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    prompt:SetBackdropColor(0.08, 0.05, 0.02, 0.97)
    local title = prompt:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -12)
    title:SetText("Would you like to update your ranks?")
    prompt.why = prompt:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    prompt.why:SetPoint("TOP", 0, -34)
    prompt.why:SetWidth(296)
    local function button(text, x, onClick)
        local b = CreateFrame("Button", nil, prompt, "UIPanelButtonTemplate")
        b:SetSize(96, 22)
        b:SetPoint("BOTTOM", x, 10)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
    end
    button("Yes, all", -102, function() prompt:Hide() Ranks.SwapAll() end)
    button("Let me pick", 0, function() prompt:Hide() Ranks.Show() end)
    button("Not now", 102, function() prompt:Hide() end)
    return prompt
end

-- Asks only when there is something to swap.
function Ranks.Check()
    if RetroTrailsDB.trainer == false or (InCombatLockdown and InCombatLockdown()) then return end
    local list = Ranks.Outdated()
    if #list == 0 then return end
    local names, seen = {}, {}
    for _, e in ipairs(list) do
        if not seen[e.name] then seen[e.name] = true names[#names + 1] = e.name end
    end
    local text = table.concat(names, ", ", 1, math.min(#names, 3))
    if #names > 3 then text = text .. " and " .. (#names - 3) .. " more" end
    local p = Prompt()
    p.why:SetText("Older ranks on your bars: " .. text)
    p:Show()
end

local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "TRAINER_CLOSED")
pcall(events.RegisterEvent, events, "PLAYER_ENTERING_WORLD")
local greeted
events:SetScript("OnEvent", function(_, event)
    if not RetroTrailsDB then return end
    if event == "TRAINER_CLOSED" then
        C_Timer.After(1, Ranks.Check)
    elseif not greeted then          -- once per login, after the spellbook has loaded
        greeted = true
        C_Timer.After(8, Ranks.Check)
    end
end)
