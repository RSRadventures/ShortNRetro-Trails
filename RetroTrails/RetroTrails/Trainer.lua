-- Trainer Reminder: new spells wait at your class trainer every even level.
local _, ns = ...

local Trainer = {}
ns.Trainer = Trainer

local Data = ns.Data
local NAMES = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
    SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }

local panel, spots, scanning, wanted

local function Class()
    local _, class = UnitClass("player")
    return class
end

-- Kept per character, so one character's visit does not clear another's reminder.
local function Me()
    return (UnitName("player") or "?") .. "-" .. ((GetRealmName and GetRealmName()) or "")
end

local function Waiting()
    RetroTrailsDB.training = RetroTrailsDB.training or {}
    return RetroTrailsDB.training[Me()]
end

local function SetWaiting(level)
    Waiting()
    RetroTrailsDB.training[Me()] = level
end

-- Every trainer of your class that your side can talk to.
local function Find(done)
    if spots then done(spots) return end
    wanted = done
    if scanning then return end
    local lib = Data.Library()
    local name = NAMES[Class() or ""]
    if not (name and lib and lib.Npc.GetAllIds) then ns.Print("Finding trainers needs QuestieDB.") return end
    local title = name .. " Trainer"
    local faction = UnitFactionGroup("player") == "Horde" and "H" or "A"
    local ids, found, i = {}, {}, 0
    for _, id in pairs(lib.Npc.GetAllIds() or {}) do ids[#ids + 1] = id end
    scanning = true
    local function step()
        for _ = 1, 600 do
            i = i + 1
            local id = ids[i]
            if not id then
                spots, scanning = found, false
                if wanted then wanted(found) end
                return
            end
            local sides = lib.Npc.subName(id) == title and lib.Npc.friendlyToFaction(id)
            if sides and sides:find(faction, 1, true) then
                for area, coords in pairs(lib.Npc.spawns(id) or {}) do
                    local map = Data.UiMap(area)
                    for _, c in ipairs(coords) do
                        if map and c[1] >= 0 then
                            found[#found + 1] = { map = map, x = c[1], y = c[2], name = lib.Npc.name(id) }
                        end
                    end
                end
            end
        end
        C_Timer.After(0, step)
    end
    step()
end

function Trainer.Arrow()
    Find(function(list)
        if #list == 0 then ns.Print("No trainer location is known for your class.") return end
        ns.Route.Track((NAMES[Class()] or "Class") .. " trainer", list)
        ns.Print("Arrow set to the nearest trainer. Right-click it to stop.")
    end)
end

local function Panel()
    if panel then return panel end
    panel = CreateFrame("Frame", "RetroTrailsTrainer", UIParent, "BackdropTemplate")
    panel:SetSize(290, 108)
    panel:SetPoint("TOP", 0, -140)
    panel:SetFrameStrata("DIALOG")
    panel:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    panel:SetBackdropColor(0.08, 0.05, 0.02, 0.97)
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -12)
    title:SetText("Time to visit your trainer!")
    panel.why = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.why:SetPoint("TOP", 0, -32)
    local function button(text, x, onClick)
        local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        b:SetSize(120, 22)
        b:SetPoint("BOTTOM", x, 10)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
    end
    button("Show me the way", -63, function() panel:Hide() Trainer.Arrow() end)
    button("Later", 63, function() panel:Hide() end)
    return panel
end

-- Prices can only be read at a trainer, so each visit is written down for later.
local function Prices()
    RetroTrailsDB.prices = RetroTrailsDB.prices or {}
    return RetroTrailsDB.prices[Me()]
end

local function Money(copper)
    if GetCoinTextureString then return GetCoinTextureString(copper) end
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

-- What the trainer will charge for everything you are high enough for; nil if never seen.
function Trainer.Cost(level)
    local list = Prices()
    if not list then return nil end
    local total, count = 0, 0
    for _, s in ipairs(list) do
        if s.level <= level then total, count = total + s.cost, count + 1 end
    end
    return total, count
end

local STATES = { available = true, unavailable = true, used = true, header = true }

local function ReadPrices()
    if not (GetNumTrainerServices and GetTrainerServiceInfo and GetTrainerServiceCost) then return end
    -- also list what you cannot learn yet, then put the filter back how it was
    local hidden = GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter
        and not GetTrainerServiceTypeFilter("unavailable")
    if hidden then SetTrainerServiceTypeFilter("unavailable", true) end
    local list = {}
    local ok, err = pcall(function()
        for i = 1, GetNumTrainerServices() do
            local info = { GetTrainerServiceInfo(i) }
            local state
            for n = 1, 5 do
                if STATES[info[n] or ""] then state = info[n] break end
            end
            if state == "available" or state == "unavailable" then
                local level = GetTrainerServiceLevelReq and GetTrainerServiceLevelReq(i) or 0
                list[#list + 1] = { cost = GetTrainerServiceCost(i) or 0, level = level or 0, now = state == "available" }
            end
        end
    end)
    if hidden then SetTrainerServiceTypeFilter("unavailable", false) end   -- put back even if reading failed
    if not ok then error(err, 0) end
    RetroTrailsDB.prices = RetroTrailsDB.prices or {}
    RetroTrailsDB.prices[Me()] = list
end

-- Weapon masters, pet trainers and riding teachers use the same window; skip those.
local function OtherTrainer()
    if IsTradeskillTrainer and IsTradeskillTrainer() then return true end
    local lib = Data.Library()
    local guid = UnitGUID and UnitGUID("npc")
    local id = guid and tonumber((select(6, strsplit("-", guid))))
    local title = id and lib and lib.Npc.subName and lib.Npc.subName(id)
    return title and title ~= (NAMES[Class() or ""] or "") .. " Trainer" or false
end

function Trainer.Remind()
    local level = Waiting()
    if RetroTrailsDB.trainer == false or not level then return end
    local p = Panel()
    local text = "New spells have been waiting since level " .. level .. "."
    local total, count = Trainer.Cost(UnitLevel and UnitLevel("player") or level)
    if not total then
        text = text .. "\nPrices show after your next trainer visit."
    elseif count > 0 then
        text = text .. "\n" .. count .. (count == 1 and " spell" or " spells") .. ", about " .. Money(total) .. ". You have "
            .. Money(GetMoney and GetMoney() or 0) .. "."
    end
    p.why:SetText(text)
    p:Show()
end

function Trainer.LevelUp(level)
    if not level or level % 2 ~= 0 then return end
    if not Waiting() then SetWaiting(level) end
    Trainer.Remind()
end

-- The box beside the trainer window. It always says something, so a problem is easy to spot.
local box

local problem            -- what went wrong while reading, if anything

local function Version()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return get and get("RetroTrails", "Version") or "?"
end

local Draw

function Trainer.Report()
    local ok, err = pcall(Draw)
    if not ok then ns.Print("Trainer box problem (please screenshot): " .. tostring(err)) end
end

function Draw()
    local list = Prices() or {}
    local total, count, nextLevel = 0, 0, nil
    for _, s in ipairs(list) do
        if s.now then
            total, count = total + s.cost, count + 1
        elseif not nextLevel or s.level < nextLevel then
            nextLevel = s.level
        end
    end
    local text
    if problem then
        text = "Something went wrong, please screenshot this:\n" .. problem
    elseif count > 0 then
        local have = GetMoney and GetMoney() or 0
        text = ("%d new %s to learn: %s\nYou have %s."):format(count, count == 1 and "spell" or "spells",
            Money(total), Money(have))
        if have < total then text = text .. " |cffff6060Short " .. Money(total - have) .. ".|r" end
    elseif #list > 0 then
        text = "Nothing new to learn right now."
        if nextLevel and nextLevel > 0 then text = text .. "\nNext spells at level " .. nextLevel .. "." end
    else
        -- say what the game gave us, for fixing
        local services = GetNumTrainerServices and GetNumTrainerServices()
        local first = services and services > 0 and { GetTrainerServiceInfo(1) } or {}
        for i = 1, 5 do first[i] = tostring(first[i]) end
        text = "I couldn't read this trainer's list.\nPlease screenshot this: " .. tostring(services) .. " / "
            .. table.concat(first, ", ", 1, 5)
    end
    if not box then
        box = CreateFrame("Frame", "RetroTrailsTrainerCost", UIParent, "BackdropTemplate")
        box:SetSize(280, 84)
        box:SetFrameStrata("DIALOG")
        box:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        box:SetBackdropColor(0.08, 0.05, 0.02, 0.97)
        local title = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 10, -10)
        title:SetText("Trail trainer")
        box.text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        box.text:SetPoint("TOPLEFT", 10, -30)
        box.text:SetWidth(260)
        box.text:SetJustifyH("LEFT")
    end
    box.text:SetText(text)
    box:ClearAllPoints()
    if ClassTrainerFrame and ClassTrainerFrame:IsShown() then
        box:SetPoint("TOPLEFT", ClassTrainerFrame, "TOPRIGHT", 4, -20)
    else
        box:SetPoint("CENTER", 320, 80)
    end
    box:Show()
end

-- You opened a class trainer: the reminder has done its job.
function Trainer.Visited()
    local checked, other = pcall(OtherTrainer)
    if checked and other then return end
    SetWaiting(nil)
    if panel then panel:Hide() end
    -- the list can arrive a moment after the window opens
    C_Timer.After(0.5, function()
        local ok, err = pcall(ReadPrices)
        problem = (not ok) and tostring(err) or nil
        Trainer.Report()
    end)
end

-- Buying a spell changes the list, so read it again.
local open, pending, quiet = false, false, 0

function Trainer.Changed()
    if not open or pending or GetTime() < quiet then return end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        if not open then return end
        quiet = GetTime() + 1          -- reading can itself announce a change
        local ok, err = pcall(ReadPrices)
        problem = (not ok) and tostring(err) or nil
        Trainer.Report()
    end)
end

function Trainer.Open(yes) open = yes end

-- /trails trainer check: run by hand with the trainer window open.
function Trainer.Check()
    local services = GetNumTrainerServices and GetNumTrainerServices()
    ns.Print("Version " .. Version() .. ". Trainer list entries: " .. tostring(services))
    local ok, err = pcall(ReadPrices)
    problem = (not ok) and tostring(err) or nil
    if problem then ns.Print("Problem: " .. problem) end
    Trainer.Report()
end

function Trainer.Toggle()
    RetroTrailsDB.trainer = RetroTrailsDB.trainer == false
    ns.Print("Trainer reminder: " .. (RetroTrailsDB.trainer and "on" or "off"))
    if not RetroTrailsDB.trainer and panel then panel:Hide() end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LEVEL_UP", "TRAINER_SHOW", "TRAINER_CLOSED", "TRAINER_UPDATE", "PLAYER_ENTERING_WORLD",
    "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" }) do
    pcall(events.RegisterEvent, events, event)
end
local greeted, seen = nil, 0
events:SetScript("OnEvent", function(_, event, arg)
    if not RetroTrailsDB then return end
    if event == "PLAYER_LEVEL_UP" then
        Trainer.LevelUp(arg)
    elseif event == "TRAINER_SHOW" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW"
        and Enum and Enum.PlayerInteractionType and arg == Enum.PlayerInteractionType.Trainer) then
        local now = GetTime()
        if now - seen > 1 then seen = now quiet = now + 1 Trainer.Open(true) Trainer.Visited() end   -- both can fire for one visit
    elseif event == "TRAINER_UPDATE" then
        Trainer.Changed()
    elseif event == "TRAINER_CLOSED" then
        Trainer.Open(false)
        if box then box:Hide() end
    elseif not greeted then          -- once per login, not on every loading screen
        greeted = true
        C_Timer.After(5, Trainer.Remind)
    end
end)
