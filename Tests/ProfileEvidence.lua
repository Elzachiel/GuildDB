local GD={bucket={},handlers={},sent={}}
function time() return 1000000 end
function UnitFactionGroup() return "Horde" end
function IsQuestFlaggedCompleted(id) return id==4903 or id==4941 end
function GD:RegisterBucket(k) self.bucket[k]={} end
function GD:RegisterRecordHandler(k,fn) self.handlers[k]=fn end
function GD:RegisterHistoryProvider() end
function GD:RegisterEventHandler() end
function CreateFrame() return {RegisterEvent=function() end,SetScript=function() end} end
function GD:QueueUIRefresh() end
function GD:PresenceName() return "Alice" end
function GD:SendRecord(...) self.sent[#self.sent+1]={...} end
assert(loadfile("Features/ProfileEvidence.lua"))("GuildDB",GD)
GD:PublishAttunementProgress()
local progress=GD:GetAttunementProgress("ALICE")
assert(progress.done==2 and progress.total==14 and progress.unknown==0)
assert(#GD.sent==1)
GD:PublishAttunementProgress()
assert(#GD.sent==1,"Do not broadcast unchanged quest progress")
assert(not GD.handlers.AP("Alice",time()+1,"Bob","H:11111111111111"))
assert(not GD.handlers.AP("Bob",time(),"Bob","H:111"))
assert(GD.handlers.AP("Bob",time(),"Bob","A:1111000000000000"))
assert(GD:GetAttunementProgress("Bob").done==4)
assert(GD:GetAttunementProgress("Alice").done==2,"Keep member quest evidence separate")
IsQuestFlaggedCompleted=nil
GD:PublishAttunementProgress(true)
assert(GD:GetAttunementProgress("Alice").unknown==14)
assert(GD:GetGearEnchant("item:123:0:0",5)=="|cffff5252No enchant|r")
assert(GD:GetGearEnchant("item:123",5)=="|cffff5252No enchant|r")
assert(not GD:GetGearEnchant("item:123:0:0",2),"Do not flag necklaces as missing an enchant")
for _,slot in ipairs({2,4,6,11,12,13,14,18,19}) do
    for _,item in ipairs({"item:123","item:123:0:0","item:123:-1:0"}) do
        assert(not GD:GetGearEnchant(item,slot),"Do not flag non-enchantable slots, including ID-only snapshots")
    end
end
GetItemInfo=function() return "Offhand",nil,2,nil,nil,nil,nil,nil,"INVTYPE_HOLDABLE" end
assert(not GD:GetGearEnchant("item:123",17),"Offhand frills cannot be enchanted")
GetItemInfo=function() return "Shield",nil,2,nil,nil,nil,nil,nil,"INVTYPE_SHIELD" end
assert(GD:GetGearEnchant("item:123",17)=="|cffff5252No enchant|r")
GetItemInfo=nil
local scans=0
_G.GuildDBEnchantScanTooltipTextLeft2={GetTextColor=function() return 0,1,0 end,GetText=function() return "+15 Strength" end}
function CreateFrame()
    return {SetOwner=function() end,ClearLines=function() end,Hide=function() end,
        SetHyperlink=function() scans=scans+1 end,NumLines=function() return 2 end}
end
assert(GD:GetGearEnchant("item:123:2564:0",16):find("+15 Strength",1,true))
GD:GetGearEnchant("item:456:2564:0",16)
assert(scans==1,"Resolve an enchant ID once, not every row refresh")
assert(GD:RequestAttunementProgress("Carol"))
local message=GD.sent[#GD.sent]
assert(message[1]=="AQ" and message[2]=="Carol" and message[6]==true,"Request progress independently with priority")
assert(not GD:RequestAttunementProgress("Carol"),"Throttle repeat requests")
assert(not GD.handlers.AQ("Bob",time(),"Carol",""),"Only the selected player answers")
assert(GD.handlers.AQ("Alice",time(),"Carol",""))
message=GD.sent[#GD.sent]
assert(message[1]=="AP" and message[6]==true,"Reply with priority attunement evidence")
assert(not GD.handlers.AQ("Alice",time(),"Carol",""),"Throttle repeat replies")
GD.roster={{name="Bob Smith"}}
assert(GD:GetAttunementProgress("Bob Smith").done==4,"Resolve unique early-login first-name snapshots")
GD.roster[2]={name="Bob Jones"}
assert(not GD:GetAttunementProgress("Bob Smith"),"Never guess among duplicate first names")
print("Profile evidence passed: quest counts, unknown data, member isolation, payload validation, deduplication, enchant presence and cached enchant names.")
