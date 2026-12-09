-- Shared quest-step evidence and client-resolved permanent enchant descriptions.
local _, GD = ...
GD:RegisterBucket("attunementProgress",function() return {} end)
GD.OnyxiaSteps={
    H={4903,4941,4974,6566,6567,6568,6569,6570,6582,6583,6584,6585,6601,6602},
    A={4182,4183,4184,4185,4186,4223,4224,4241,4242,4264,4282,4322,6402,6403,6501,6502},
}
local function apply(id,ts,author,payload)
    if not GD.bucket or id:lower()~=author:lower() or ts>time()+60 or ts<time()-30*86400 then return false end
    local faction,states=payload:match("^([HA]):([01u]+)$")
    if not faction or #states~=#GD.OnyxiaSteps[faction] then return false end
    local previous=GD.bucket.attunementProgress[id:lower()]
    if previous and previous.ts>=ts then return false end
    local _,done=states:gsub("1","")
    local _,unknown=states:gsub("u","")
    GD.bucket.attunementProgress[id:lower()]={done=done,total=#states,unknown=unknown,states=states,faction=faction,ts=ts,by=author,payload=payload}
    GD.attunementRevision=(GD.attunementRevision or 0)+1
    GD:QueueUIRefresh()
    return true
end
GD:RegisterRecordHandler("AP",apply,20)
GD:RegisterHistoryProvider(function()
    for _,record in pairs(GD.bucket and GD.bucket.attunementProgress or {}) do
        if record.ts>=time()-30*86400 then GD:SendRecord("AP",record.by,record.ts,record.by,record.payload) end
    end
end)
function GD:PublishAttunementProgress(force)
    if not self.bucket or not UnitFactionGroup then return end
    local faction=UnitFactionGroup("player")
    faction=faction=="Horde" and "H" or faction=="Alliance" and "A" or nil
    if not faction then return end
    local get=C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
    local states={}
    for _,quest in ipairs(self.OnyxiaSteps[faction]) do
        local ok,done=false,nil
        if get then ok,done=pcall(get,quest) end
        states[#states+1]=ok and type(done)=="boolean" and (done and "1" or "0") or "u"
    end
    local payload=faction..":"..table.concat(states)
    local name=self:PresenceName()
    local previous=self.bucket.attunementProgress[name:lower()]
    if not force and previous and previous.payload==payload and previous.ts>time()-86400 then return end
    local stamp=math.max(time(),previous and previous.ts+1 or 0)
    if apply(name,stamp,name,payload) then self:SendRecord("AP",name,stamp,name,payload,true); return true end
end
function GD:GetAttunementProgress(name)
    local record=self.bucket and self.bucket.attunementProgress and self.bucket.attunementProgress[tostring(name):lower()]
    if not record and self.bucket then
        -- An early-login snapshot may have only the first name. Accept it only
        -- when the current roster makes that identity unambiguous.
        local first=tostring(name):match("^(%S+)")
        local count=0
        for _,member in ipairs(self.roster or {}) do
            if member.name:match("^(%S+)"):lower()==tostring(first):lower() then count=count+1 end
        end
        if count==1 then record=self.bucket.attunementProgress[tostring(first):lower()] end
    end
    if record and record.ts>=time()-30*86400 then return record end
end
local requestBucket, requested, replied = nil, {}, nil
local function resetRequests()
    if requestBucket~=GD.bucket then requestBucket,requested,replied=GD.bucket,{},nil end
end
function GD:RequestAttunementProgress(name)
    if not self.bucket or tostring(name):lower()==self:PresenceName():lower() then return false end
    resetRequests()
    local record=self:GetAttunementProgress(name)
    if record and record.ts>=time()-120 and record.unknown==0 then return false end
    local now=GetTime and GetTime() or time()
    local previous=requested[name:lower()]
    if previous and now-previous<15 then return false end
    requested[name:lower()]=now
    self:SendRecord("AQ",name,time(),self:PresenceName(),"",true)
    return true
end
GD:RegisterRecordHandler("AQ",function(id,stamp,author,payload)
    if not GD.bucket or id:lower()~=GD:PresenceName():lower() or math.abs(time()-stamp)>60 or payload~="" then return false end
    resetRequests()
    local now=GetTime and GetTime() or time()
    if replied and now-replied<5 then return false end
    replied=now
    return GD:PublishAttunementProgress(true)
end,1)
local watcher=CreateFrame("Frame")
local pending=false
local function schedule()
    if pending then return end
    pending=true
    local function run() pending=false; GD:PublishAttunementProgress() end
    if C_Timer and C_Timer.After then C_Timer.After(2,run) else run() end
end
for _,event in ipairs({"PLAYER_ENTERING_WORLD","QUEST_TURNED_IN","QUEST_LOG_UPDATE"}) do pcall(watcher.RegisterEvent,watcher,event) end
watcher:SetScript("OnEvent",schedule)
local elapsedTotal=0
watcher:SetScript("OnUpdate",function(_,elapsed)
    elapsedTotal=elapsedTotal+elapsed
    if elapsedTotal<2 then return end
    elapsedTotal=0
    if GD.activeTab=="Roster" and GD.frame and GD.frame:IsShown() and GD.frame.memberSheetTab=="Access" and GD.selectedRosterName then
        GD:RequestAttunementProgress(GD.selectedRosterName)
    end
end)
GD:RegisterEventHandler("GUILDDB_GUILD_READY",schedule)

local enchantNames, attempts, tooltip = {}, {}, nil
local enchantSlots={[1]=true,[3]=true,[5]=true,[7]=true,[8]=true,[9]=true,[10]=true,[15]=true,[16]=true}
function GD:GetGearEnchant(item,slot)
    if type(item)~="string" or not item:match("^item:%d+") then return nil end
    local id=tonumber(item:match("^item:%d+:(%-?%d+)"))
    if not id or id<=0 then
        local eligible=enchantSlots[slot] or false
        local getInfo=C_Item and C_Item.GetItemInfo or GetItemInfo
        if slot==17 and getInfo then
            local ok,_,_,_,_,_,_,_,_,inventoryType=pcall(getInfo,item)
            eligible=ok and (inventoryType=="INVTYPE_SHIELD" or inventoryType=="INVTYPE_WEAPON" or inventoryType=="INVTYPE_WEAPONOFFHAND")
        end
        return eligible and "|cffff5252No enchant|r" or nil
    end
    if not enchantNames[id] and (attempts[id] or 0)<3 then
        attempts[id]=(attempts[id] or 0)+1
        local ok=pcall(function()
            if not tooltip then tooltip=CreateFrame("GameTooltip","GuildDBEnchantScanTooltip",UIParent,"GameTooltipTemplate") end
            tooltip:SetOwner(UIParent,"ANCHOR_NONE")
            tooltip:ClearLines()
            -- Isolate the enchant on a plain item so green set bonuses or item
            -- effects on the actual equipment cannot be mistaken for its name.
            tooltip:SetHyperlink("item:2589:"..id..":0:0:0:0:0:0:0")
            for i=2,tooltip:NumLines() do
                local line=_G["GuildDBEnchantScanTooltipTextLeft"..i]
                if line then
                    local r,g,b=line:GetTextColor()
                    local text=line:GetText()
                    if text and text~="" and g>.8 and r<.2 and b<.2 then enchantNames[id]=text; break end
                end
            end
        end)
        if tooltip and tooltip.Hide then tooltip:Hide() end
    end
    return "|cff4dd973Enchanted: "..(enchantNames[id] or "enchant #"..id.." (details unavailable)").."|r"
end
