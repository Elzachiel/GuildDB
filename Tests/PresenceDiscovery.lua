-- Run from the addon root: lua Tests/PresenceDiscovery.lua
-- Exercise the full runtime transport with delayed/missing replies and a backlog.
local now, sent = 100, {}
time = function() return 1800000000 + math.floor(now) end
GetTime = function() return now end
GetUnitName = function() return "Alice Smith" end
SlashCmdList = {}
C_Timer = { After = function() end }
local roster = { "Alice Smith", "Bob Jones", "Bob Reed", "Charlie" }
GetNumGuildMembers = function() return #roster end
GetGuildRosterInfo = function(i) return roster[i], "Member", 3, 60, "Mage", "City", "", "", true end
CreateFrame = function()
    return { RegisterEvent = function() end, IsEventRegistered = function() return true end,
        SetScript = function(self, event, handler) self[event] = handler end }
end
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return true end,
    SendAddonMessage = function(prefix, message, channel)
        assert(prefix == "GDB" and channel == "GUILD")
        sent[#sent + 1] = message
        return 0
    end,
}
local GD = {}
assert(loadfile("Core/Runtime.lua"))("GuildDB", GD)
GD.bucket = { addonUsers = {} }
for i = 1, 100 do GD:Enqueue("AN|large-bulk-sync-" .. i) end
local frame = GD.eventFrame
local function tick(at) now = at; frame:OnUpdate(0.1) end
local function receive(message, sender) frame:OnEvent("CHAT_MSG_ADDON", "GDB", message, "GUILD", sender) end
assert(GD:RequestPresence())
tick(100)
assert(sent[1] == "V|0.3.0|Alice Smith|1", "Discovery must bypass bulk sync and fragmentation")
tick(100.1)
assert(sent[2] == "H|0.3.0", "Preserve legacy heartbeat compatibility")
tick(104.1)
assert(sent[#sent] == "V|0.3.0|Alice Smith|1", "Retry when online members have not replied")
receive("V|0.2.70|Bob Jones|0", "Bob")
receive("H|0.2.71", "Charlie")
receive("H|0.3.0", "Bob")
assert(GD:GetLiveAddonVersion("Bob Jones") == "0.2.70")
assert(GD:GetLiveAddonVersion("Bob Reed") == nil, "An ambiguous shortened sender must not populate another member")
assert(GD:GetLiveAddonVersion("Charlie") == "0.2.71")
tick(110.2)
assert(GD.presenceDiscovery.retries == 2)
tick(116.1)
assert(GD.presenceDiscovery == nil, "Discovery must finish even when a member never responds")
receive("V|0.3.0|Bob Reed|1", "Bob")
assert(GD:GetLiveAddonVersion("Bob Reed") == "0.3.0")
tick(119.2)
assert(sent[#sent]:match("^V|0%.3%.0|Alice Smith|0$"), "A response must not request more responses")
GD:Enqueue("V|0.3.0|Alice Smith|0", false, true)
GD:Enqueue("V|0.3.0|Alice Smith|1", false, true)
local versions = 0
for _, message in ipairs(GD.presenceQueue) do if message:match("^V|") then versions = versions + 1 end end
assert(versions == 1, "Coalesce pending discovery packets")
GD.liveQueue = { "DKB|bid" }
assert(GD:GetAddonSendQueue() == GD.liveQueue, "Critical live DKP traffic keeps priority")
assert(GD.version == "0.3.0")
-- A stale Lua label must not override the installed TOC version. Receiving a
-- different peer version must never change our own advertised version.
GetAddOnMetadata = function(addon, field)
    assert(addon == "GuildDB" and field == "Version")
    return "0.2.71"
end
assert(GD:RefreshInstalledVersion() == "0.2.71")
receive("V|0.3.0|Bob Jones|0", "Bob")
assert(GD.version == "0.2.71")
assert(GD:GetLiveAddonVersion("Bob Jones") == "0.3.0")
GetAddOnMetadata = function() return "0.3.0" end
assert(GD:RefreshInstalledVersion() == "0.3.0")
print("Presence discovery passed: backlog bypass, retries, legacy replies, full/ambiguous names, bounded timeout, no reply loop, coalescing, and DKP priority.")
