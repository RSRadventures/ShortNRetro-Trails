-- Pet Skill Alert: speaks up when a beast in this zone can teach a hunter something new.
local _, ns = ...

local PetAlert = {}
ns.PetAlert = PetAlert

local TAME_LEVEL = 10
local panel, queue, at
local told = {}                      -- zone:skill:rank already mentioned this session

local function Me()
    return (UnitName("player") or "?") .. "-" .. ((GetRealmName and GetRealmName()) or "")
end

local function Hunter()
    local _, class = UnitClass("player")
    return class == "HUNTER"
end

-- skill name -> { [rank] = true } that this character has learned
local function Known()
    RetroTrailsDB.petKnown = RetroTrailsDB.petKnown or {}
    RetroTrailsDB.petKnown[Me()] = RetroTrailsDB.petKnown[Me()] or {}
    return RetroTrailsDB.petKnown[Me()]
end

function PetAlert.Learn(skill, rank)
    if not (skill and rank and ns.PetData.skills[skill]) then return end
    Known()[skill] = Known()[skill] or {}
    Known()[skill][rank] = true
end

-- For each skill, the best new rank that a beast in this zone teaches and you can use now.
function PetAlert.News(map, level)
    local list = {}
    for _, skill in ipairs(ns.Pets.skills) do
        local name = skill[1]
        local ranks = ns.PetData.skills[name] or {}
        local highest = 0                              -- a rank you know covers the ones below it
        for rank in pairs(Known()[name] or {}) do highest = math.max(highest, rank) end
        local best
        for rank, entry in pairs(ranks) do
            if rank > highest and entry[1] <= level and (not best or rank > best.rank) then
                local here = {}
                for i = 2, #entry do
                    local beast = ns.Pets.Find(math.abs(entry[i]))
                    if beast and beast.maps[map] and beast.min <= level then here[#here + 1] = beast end
                end
                if #here > 0 then
                    table.sort(here, function(a, b) return a.min < b.min end)
                    best = { skill = name, rank = rank, beasts = here }
                end
            end
        end
        if best then list[#list + 1] = best end
    end
    return list
end

local Show

local function Panel()
    if panel then return panel end
    panel = CreateFrame("Frame", "RetroTrailsPetAlert", UIParent, "BackdropTemplate")
    panel:SetSize(340, 110)
    panel:SetPoint("TOP", 0, -320)
    panel:SetFrameStrata("DIALOG")
    panel:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    panel:SetBackdropColor(0.08, 0.05, 0.02, 0.97)
    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.title:SetPoint("TOP", 0, -12)
    panel.text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.text:SetPoint("TOP", 0, -32)
    panel.text:SetWidth(320)
    local function button(text, x, onClick)
        local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        b:SetSize(104, 22)
        b:SetPoint("BOTTOM", x, 10)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
    end
    button("Show me", -108, function()
        local news = queue[at]
        local spots = {}
        for _, beast in ipairs(news.beasts) do
            for _, spot in ipairs(beast.spots) do spots[#spots + 1] = spot end
        end
        if #spots == 0 then
            ns.Print("No spot has been reported for it yet (it may be inside a dungeon).")
        else
            ns.Route.Track(news.skill .. " rank " .. news.rank .. " beast", spots)
        end
        panel:Hide()
    end)
    button("I know it", 0, function()
        local news = queue[at]
        PetAlert.Learn(news.skill, news.rank)
        Show(at + 1)
    end)
    button("Next", 108, function() Show(at + 1) end)
    return panel
end

function Show(index)
    local news = queue and queue[index]
    local p = Panel()
    if not news then p:Hide() return end
    at = index
    local first = news.beasts[1]
    local more = #news.beasts - 1
    p.title:SetText(("A beast here can teach %s rank %d!"):format(news.skill, news.rank))
    p.text:SetText(("%s, level %d%s%s"):format(first.name, first.min,
        more > 0 and (" and " .. more .. (more == 1 and " other" or " others")) or "",
        #queue > 1 and ("\n" .. index .. " of " .. #queue) or ""))
    p:Show()
end

-- preview: ignore the level 10 limit and what was already mentioned
function PetAlert.Check(preview)
    if not preview and (RetroTrailsDB.petAlert == false or not Hunter()) then return end
    local level = UnitLevel("player")
    if level < TAME_LEVEL and not preview then return end
    local map = C_Map.GetBestMapForUnit("player")
    if not map then return end
    local fresh = {}
    for _, news in ipairs(PetAlert.News(map, preview and math.max(level, TAME_LEVEL) or level)) do
        local key = map .. ":" .. news.skill .. ":" .. news.rank
        if preview or not told[key] then
            told[key] = true
            fresh[#fresh + 1] = news
        end
    end
    if #fresh == 0 then
        if preview then ns.Print("No new pet skill is known from beasts in this zone.") end
        return
    end
    queue = fresh
    Show(1)
end

function PetAlert.Command(word)
    if word == "off" or word == "on" then
        RetroTrailsDB.petAlert = word == "on"
        ns.Print("Pet skill alert: " .. word)
        if word == "off" and panel then panel:Hide() end
    elseif word == "reset" then
        RetroTrailsDB.petKnown[Me()] = nil
        told = {}
        ns.Print("Forgot which pet skills you know.")
    else
        PetAlert.Check(true)
    end
end

-- "Bite (Rank 2)" in a learning message, or in the Beast Training window
local function Parse(text)
    local rank = tonumber(text:match("Rank (%d+)") or "")
    if not rank then return end
    for name in pairs(ns.PetData.skills) do
        if text:find(name, 1, true) then return name, rank end
    end
end

local function ReadTraining()
    if not (GetNumCrafts and GetCraftInfo) then return end
    for i = 1, GetNumCrafts() do
        local name, sub = GetCraftInfo(i)
        if name and sub then PetAlert.Learn(Parse(name .. " " .. sub)) end
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_LEVEL_UP",
    "CHAT_MSG_SYSTEM", "CRAFT_SHOW" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, arg)
    if not RetroTrailsDB then return end
    if event == "CRAFT_SHOW" then
        if Hunter() then pcall(ReadTraining) end
    elseif event == "CHAT_MSG_SYSTEM" then
        if Hunter() and type(arg) == "string" and not (issecretvalue and issecretvalue(arg))
            and arg:find("learned") then
            PetAlert.Learn(Parse(arg))
        end
    else
        C_Timer.After(7, PetAlert.Check)
    end
end)
