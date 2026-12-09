-- Run from the addon root: lua Tests/GearInspect.lua
local now, notices, combat, empty = 100, 0, false, false
time = function() return 1800000000 + now end
GetTime = function() return now end
local units = { target = {name="Bob Smith", guid="BobGUID", can=true} }
UnitExists = function(unit) return units[unit] ~= nil end
UnitIsPlayer = UnitExists
GetUnitName = function(unit) return units[unit] and units[unit].name end
UnitGUID = function(unit) return units[unit] and units[unit].guid end
CanInspect = function(unit) return units[unit].can end
InCombatLockdown = function() return combat end
NotifyInspect = function() notices = notices + 1 end
GetInventoryItemLink = function(unit, slot)
    if not empty and slot == 1 then return "|Hitem:12345:0:0|h[Test helm]|h" end
end
local watcher
CreateFrame = function()
    watcher = {RegisterEvent=function() end, SetScript=function(self, name, fn) self[name]=fn end}
    return watcher
end
local GD = { bucket = {}, roster = {{name="Alice"},{name="Bob Smith"},{name="Bob Jones"},{name="Carol"}} }
function GD:RegisterBucket(name, default) self.bucket[name] = default() end
function GD:QueueUIRefresh() end
function GD:PresenceName() return "Alice" end
function GD:PublishCharacterSheet() return true end
local shared = { gear={"item:99999"}, ts=time()-200, keys="100000", attunements="quuu" }
function GD:GetCharacterSheet(name) if name == "Bob Smith" then return shared end end
assert(loadfile("Features/GearInspect.lua"))("GuildDB",GD)
assert(GD:RequestGearInspect("Bob Smith",true) and notices==1)
watcher:OnEvent("INSPECT_READY","UnrelatedGUID")
local _, busy = GD:GetGearInspectStatus("Bob Smith"); assert(busy)
watcher:OnEvent("INSPECT_READY","BobGUID")
local gear, source = GD:GetMemberGear("Bob Smith")
assert(source=="inspect" and gear.gear[1]=="item:12345:0:0" and gear.gear[2]=="?" and gear.partial)
assert(shared.gear[1]=="item:99999" and shared.keys=="100000" and shared.attunements=="quuu")
assert(not GD:RequestGearInspect("Bob Smith",true) and notices==1,"Do not repeat a recent automatic scan")
now=104
units.target={name="Carol",guid="CarolGUID",can=true}
assert(GD:RequestGearInspect("Carol",false))
units.target={name="Bob Smith",guid="BobGUID",can=true}
watcher:OnEvent("INSPECT_READY","CarolGUID")
assert(not GD.bucket.inspectedGear.Carol,"A changed target must not be saved as the pending member")
now=108; units.target.name="Bob"
assert(not GD:RequestGearInspect("Bob Smith",false),"Never guess among two members with the same first name")
units.target.name="Bob Smith"; empty=true
assert(GD:RequestGearInspect("Bob Smith",false))
watcher:OnEvent("INSPECT_READY","BobGUID")
assert(GD:GetMemberGear("Bob Smith")==gear,"Empty responses must preserve previous data")
now=112; empty=false
assert(GD:RequestGearInspect("Bob Smith",false))
now=121; watcher:OnUpdate()
_,busy=GD:GetGearInspectStatus("Bob Smith");assert(not busy)
now=125;units.target.can=false
assert(not GD:RequestGearInspect("Bob Smith",false))
units.target.can=true;combat=true
assert(not GD:RequestGearInspect("Bob Smith",false))
combat=false;InspectFrame={IsShown=function() return true end}
assert(not GD:RequestGearInspect("Bob Smith",false));InspectFrame=nil
assert(GD:RequestGearInspect("Bob Smith",false))
local oldBucket=GD.bucket;GD.bucket={inspectedGear={}}
watcher:OnEvent("INSPECT_READY","BobGUID")
assert(next(GD.bucket.inspectedGear)==nil,"Do not copy an old guild's in-flight inspection into a new guild")
GD.bucket=oldBucket
shared.ts=time()+1
assert(GD:GetMemberGear("Bob Smith")==shared,"A newer self-published snapshot takes precedence")
local savedGear=shared.gear
shared.gear={}
local usable,source=GD:GetMemberGear("Bob Smith")
assert(usable and source=="inspect","An empty shared snapshot must not hide inspected equipment")
shared.gear=savedGear
assert(GD:RequestGearInspect("Alice",false))
NotifyInspect=nil
now=130
assert(not GD:RequestGearInspect("Carol",false))
GD.activeTab, GD.selectedRosterName = "Roster", "Bob Smith"
GD.frame = {memberSheetTab="Gear", IsShown=function() return true end}
local revision = GD.inspectRevision
watcher:OnEvent("PLAYER_TARGET_CHANGED")
assert(GD.inspectRevision > revision,"Nearby unit changes must invalidate the roster's fast refresh")
NotifyInspect = function() notices = notices + 1 end
shared.ts = time() - 300
GD.bucket.inspectedGear = {}
now = 134
local beforeAutomatic = notices
watcher:OnUpdate()
assert(notices == beforeAutomatic + 1, "An open Gear view must inspect without a button press")
watcher:OnEvent("INSPECT_READY", "BobGUID")
GD.frame.IsShown = function() return false end
now = 400
watcher:OnUpdate()
assert(notices == beforeAutomatic + 1, "Do not inspect automatically while the window is hidden")
GD.frame.IsShown = function() return true end
units.target = {name="Carol",guid="CarolGUID",can=false}
GD.selectedRosterName = "Carol"
now = 402; watcher:OnUpdate()
assert(notices == beforeAutomatic + 1)
units.target.can = true
now = 414; watcher:OnUpdate()
assert(notices == beforeAutomatic + 2, "Retry automatically when the selected member comes into range")
print("Forever gear inspection passed: GUID matching, unrelated events, target changes, partial/empty data, name ambiguity, throttle/cache, range, combat, timeout, guild isolation, and shared-data precedence.")
