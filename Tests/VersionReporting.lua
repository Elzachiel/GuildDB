-- Run from the addon root: lua Tests/VersionReporting.lua
-- Exercise the production lookup functions without starting the WoW runtime.
local file = assert(io.open("Core/Runtime.lua", "r"))
local source = file:read("*a")
file:close()
local keyStart = assert(source:find("local function peerNameKey(", 1, true))
local keyEnd = assert(source:find("local registerPrefix", keyStart, true))
local lookupStart = assert(source:find("function GD:GetLiveAddonVersion(", 1, true))
local lookupEnd = assert(source:find("function GD:RequestPresence(", lookupStart, true))
local now = 101
GetTime = function() return now end
local GD = {
    version = "0.2.72",
    bucket = { addonUsers = { bob = { version = "0.3.0" } } },
    addonPresence = { Bob = { version = "0.3.0", seen = 100 } },
}
function GD:PresenceName() return "Alice" end
local compile = loadstring or load
assert(compile("local GD = ...\n" .. source:sub(keyStart, keyEnd - 1)
    .. source:sub(lookupStart, lookupEnd - 1)))(GD)
assert(GD:GetAddonVersionLabel("Alice") == "0.2.72")
assert(GD:GetAddonVersionLabel("Bob") == "0.3.0", "Fresh reports must not be relabeled")
now = 300
assert(GD:GetAddonVersionLabel("Bob") == "?", "Expired reports must not look current")
assert(GD:GetAddonVersion("Bob") == "0.3.0", "Preserve the last report for member details")
GD.addonPresence.Bob = { version = "0.2.72", seen = now }
assert(GD:GetAddonVersionLabel("Bob") == "0.2.72", "Fresh reports replace stale reports")
GD.addonPresence = {}
assert(GD:GetAddonVersionLabel("Bob") == "?", "Saved reports alone are not live evidence")
assert(GD:GetAddonVersionLabel("Unknown") == "-")
assert(GD.version == "0.2.72", "Lookup must never change the local version")
print("Version reporting passed: fresh, expired, cached-only, updated, local, and unknown reports.")
