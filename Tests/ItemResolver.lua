-- Run from the addon root: lua Tests/ItemResolver.lua
local callbacks, frames, cached, requested, primes = {}, {}, {}, {}, 0
UIParent = {}
C_Timer = { After = function(_, callback) callbacks[#callbacks + 1] = callback end }
CreateFrame = function(kind)
    local frame = { RegisterEvent = function() end, SetScript = function(self, _, fn) self.handler = fn end }
    if kind == "GameTooltip" then
        frame.SetOwner, frame.Hide = function() end, function() end
        frame.SetHyperlink = function() primes = primes + 1 end
    end
    frames[#frames + 1] = frame
    return frame
end
GetItemInfo = function(item)
    -- Some Forever builds resolve a numeric ID before a complete item string.
    if type(item) == "number" and cached[item] then
        return "Test equipment", "link", 3, 60, 1, "Armor", "Plate", 1, "HEAD", 777
    end
end
GetItemIcon = function(id) if id == 42 then return 777 end end
GetItemInfoInstant = function(id) if id == 84 then return id, "Armor", "Plate", "HEAD", 555 end end
C_Item = { RequestLoadItemDataByID = function(id) requested[id] = (requested[id] or 0) + 1 end }
local GD = { refreshes = 0 }
function GD:QueueUIRefresh() self.refreshes = self.refreshes + 1 end
assert(loadfile("UI/ItemResolver.lua"))("GuildDB", GD)
local events = frames[1]
local name, icon, quality, loading = GD:GetSheetItemInfo("item:42:0:0")
assert(name == nil and icon == 777 and loading and requested[42] == 1)
GD:GetSheetItemInfo("item:42:0:0")
assert(requested[42] == 1, "Deduplicate in-flight item loads")
cached[42] = true
C_Item.GetItemInfo = function() return nil end -- Partial modern API must not mask a working legacy API.
events:handler("GET_ITEM_INFO_RECEIVED", 42, true)
assert(GD.itemDataRevision == 1 and GD.refreshes == 1, "Loaded items must invalidate the roster fast path")
name, icon, quality = GD:GetSheetItemInfo("item:42:0:0")
assert(name == "Test equipment" and icon == 777 and quality == 3)
local _, instantIcon = GD:GetSheetItemInfo("item:84")
assert(instantIcon == 555, "Instant icon lookup must not depend on cached names")
GD:GetSheetItemInfo("item:99")
for round = 1, 5 do
    local pending = callbacks; callbacks = {}
    for _, callback in ipairs(pending) do callback() end
    GD:GetSheetItemInfo("item:99")
end
assert(requested[99] == 3, "Missing items must not retry forever")
C_Item.RequestLoadItemDataByID = nil
GD:GetSheetItemInfo("item:123")
assert(primes == 1, "Legacy clients must prime their private tooltip cache")
assert(GD:GetSheetItemInfo("invalid") == nil)
print("Item resolver passed: uncached names, numeric-ID fallback, independent icons, event invalidation, request deduplication, bounded retry, and legacy cache priming.")
