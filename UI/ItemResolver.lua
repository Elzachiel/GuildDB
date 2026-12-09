-- Item-cache requests and invalidation for shared equipment, including classic clients.
local _, GD = ...
local requests, queryTooltip = {}, nil
local recipeRefreshPending=false
GD.itemDataRevision = 0
local function invalidate()
    GD.itemDataRevision = GD.itemDataRevision + 1
    if GD.activeTab=="Crafters" and GD.frame and GD.frame.crafters and GD.frame.crafters.recipeMode and C_Timer and C_Timer.After then
        if not recipeRefreshPending then
            recipeRefreshPending=true
            C_Timer.After(0.15,function() recipeRefreshPending=false; GD:QueueUIRefresh() end)
        end
        return
    end
    GD:QueueUIRefresh()
end
local function callInfo(get, item)
    if type(get) ~= "function" then return end
    local ok, name, _, quality, _, _, _, _, _, _, icon = pcall(get, item)
    if ok then return name, icon, quality end
end
local function read(item)
    local name, icon, quality = callInfo(C_Item and C_Item.GetItemInfo, item)
    if name then return name, icon, quality end
    local legacyName, legacyIcon, legacyQuality = callInfo(GetItemInfo, item)
    return legacyName, icon or legacyIcon, quality or legacyQuality
end
local function request(id)
    local record = requests[id] or { attempts = 0 }
    requests[id] = record
    if record.waiting or record.attempts >= 3 then return end
    record.attempts, record.waiting = record.attempts + 1, true
    local requested = false
    if C_Item and C_Item.RequestLoadItemDataByID then
        local ok, result = pcall(C_Item.RequestLoadItemDataByID, id)
        requested = ok and result ~= false
    end
    if not requested then
        -- Older clients can prime custom-item data through a private tooltip.
        -- Never reuse the player's visible tooltip for background cache work.
        if queryTooltip == nil then
            local ok, tooltip = pcall(CreateFrame, "GameTooltip", "GuildDBItemCacheTooltip", UIParent, "GameTooltipTemplate")
            queryTooltip = ok and tooltip or false
        end
        if queryTooltip and queryTooltip.SetHyperlink then
            pcall(function() queryTooltip:SetOwner(UIParent, "ANCHOR_NONE"); queryTooltip:SetHyperlink("item:" .. id); queryTooltip:Hide() end)
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(3, function()
            if requests[id] ~= record then return end
            record.waiting = false
            invalidate()
        end)
    end
end
function GD:GetSheetItemInfo(item)
    local id = tonumber(type(item) == "string" and item:match("item:(%d+)") or item)
    if not id then return end
    local name, icon, quality = read(item)
    if not name then
        local baseName, baseIcon, baseQuality = read(id)
        name, icon, quality = baseName, icon or baseIcon, quality or baseQuality
    end
    if not icon then
        local getIcon = C_Item and C_Item.GetItemIconByID or GetItemIcon
        if getIcon then local ok, value = pcall(getIcon, id); if ok then icon = value end end
        if not icon and GetItemIcon then local ok, value = pcall(GetItemIcon, id); if ok then icon = value end end
    end
    if not icon then
        local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
        if instant then local ok, _, _, _, _, value = pcall(instant, id); if ok then icon = value end end
    end
    if name then requests[id] = nil; return name, icon, quality, false end
    request(id)
    return nil, icon, quality, requests[id] and (requests[id].waiting or requests[id].attempts < 3)
end
local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "GET_ITEM_INFO_RECEIVED")
pcall(events.RegisterEvent, events, "ITEM_DATA_LOAD_RESULT")
events:SetScript("OnEvent", function(_, _, id, success)
    id = tonumber(id)
    if not id or not requests[id] then return end
    if success ~= false and read(id) then requests[id] = nil end
    invalidate()
end)
