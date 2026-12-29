-- Town Helper: sells grey junk and repairs at vendors, and warns when bags fill up.
local _, ns = ...

local Town = {}
ns.Town = Town

local LOW = 3                    -- warn when this many free slots, or fewer
local window, warned, selling, atVendor

local OPTIONS = {
    { key = "sell", label = "Sell grey junk at vendors" },
    { key = "repair", label = "Repair at vendors that can (your own money)" },
    { key = "bags", label = "Warn when bags are nearly full" },
}

local function On(key)
    RetroTrailsDB.town = RetroTrailsDB.town or {}
    return RetroTrailsDB.town[key] ~= false
end

local function Money(copper)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

local function Junk()
    local list = {}
    local box = C_Container
    if not box then return list end
    for bag = 0, 4 do
        for slot = 1, box.GetContainerNumSlots(bag) or 0 do
            local item = box.GetContainerItemInfo(bag, slot)
            if item and item.quality == 0 and not item.hasNoValue and not item.isLocked then
                local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
                local each = get and item.hyperlink and select(11, get(item.hyperlink)) or 0
                list[#list + 1] = { bag = bag, slot = slot, id = item.itemID,
                    value = each * (item.stackCount or 1) }
            end
        end
    end
    return list
end

-- One at a time: the server ignores sales sent all at once.
local function Sell()
    if selling then return end
    local list = Junk()
    if #list == 0 then return end
    selling = true
    local i, count, total = 0, 0, 0
    local function step()
        i = i + 1
        local entry = list[i]
        if entry and atVendor then
            -- only if the same thing is still there; away from a vendor this would use the item
            local item = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
            if item and item.itemID == entry.id and item.quality == 0 then
                C_Container.UseContainerItem(entry.bag, entry.slot)
                count, total = count + 1, total + entry.value
            end
            C_Timer.After(0.2, step)
        else
            selling = false
            if count > 0 then
                ns.Print(("Sold %d junk %s%s."):format(count, count == 1 and "item" or "items",
                    total > 0 and (" for " .. Money(total)) or ""))
            end
        end
    end
    step()
end

local function Repair()
    if not (CanMerchantRepair and CanMerchantRepair()) then return end
    local cost, needed = GetRepairAllCost()
    if not needed or not cost or cost <= 0 then return end
    if (GetMoney and GetMoney() or 0) < cost then
        ns.Print("Repairs cost " .. Money(cost) .. ", more than you have.")
        return
    end
    RepairAllItems()
    ns.Print("Repaired your gear for " .. Money(cost) .. ".")
end

-- Holding Shift while you open a vendor skips selling and repairing that time.
function Town.Vendor()
    atVendor = true
    if IsShiftKeyDown and IsShiftKeyDown() then return end
    if On("repair") then Repair() end
    if On("sell") then Sell() end
end

function Town.Left() atVendor = false end

-- Ordinary bags only, so a quiver or ammo pouch does not count as room.
function Town.Free()
    local box = C_Container
    if not (box and box.GetContainerNumFreeSlots) then return nil end
    local free = 0
    for bag = 0, 4 do
        local n, kind = box.GetContainerNumFreeSlots(bag)
        if not kind or kind == 0 then free = free + (n or 0) end
    end
    return free
end

function Town.Bags()
    local free = Town.Free()
    if not free or not On("bags") then return end
    if free > LOW then warned = false return end
    if warned then return end
    warned = true
    local text = free == 0 and "Your bags are full!"
        or ("Bags nearly full: " .. free .. (free == 1 and " slot" or " slots") .. " left.")
    ns.Print(text)
    if UIErrorsFrame then UIErrorsFrame:AddMessage(text, 1, 0.8, 0.2) end
end

function Town.Render()
    if not (window and window:IsShown()) then return end
    window:Clear()
    window:Line("|cffaaaaaaClick to turn on or off.\nHold Shift when opening a vendor to skip once.|r")
    for _, option in ipairs(OPTIONS) do
        window:Line((On(option.key) and "|cff40ff40[On]|r  " or "|cffff6060[Off]|r  ") .. option.label, 0, function()
            local now = On(option.key)
            RetroTrailsDB.town[option.key] = not now
            warned = false
            Town.Render()
        end)
    end
end

function Town.Toggle()
    if window and window:IsShown() then window:Hide() return end
    if not window then window = ns.UI.MakeWindow("Town", "Town Helper", 340, 200, 200) end
    window:SetFrameStrata("DIALOG")
    window:Show()
    Town.Render()
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "MERCHANT_SHOW", "MERCHANT_CLOSED", "BAG_UPDATE_DELAYED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
    if not RetroTrailsDB then return end
    if event == "MERCHANT_SHOW" then
        Town.Vendor()
    elseif event == "MERCHANT_CLOSED" then
        Town.Left()
    else
        Town.Bags()
    end
end)
