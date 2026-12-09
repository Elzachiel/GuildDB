-- Verify work scales with distinct recipes, not guild members x recipes x refreshes.
local GD={bucket={},roster={},ForeverRecipes={},handlers={}}
function time() return 10000000 end
function CreateFrame() return {RegisterEvent=function() end,SetScript=function() end} end
function GD:RegisterBucket(k) self.bucket[k]={} end
function GD:RegisterRecordHandler(k,fn) self.handlers[k]=fn end
function GD:RegisterHistoryProvider() end
function GD:RegisterEventHandler() end
function GD:QueueUIRefresh() end
assert(loadfile("Features/Recipes.lua"))("GuildDB",GD)
local spellCalls,itemCalls=0,0
C_Spell={GetSpellInfo=function(id) spellCalls=spellCalls+1;return {name="Recipe "..id,iconID=1} end}
function GD:GetSheetItemInfo() itemCalls=itemCalls+1;error("Offscreen item resolution is forbidden") end
local ids={}
for i=1,1000 do ids[i]=1000+i;GD.ForeverRecipes[1000+i]={171,2000+i} end
for i=1,80 do
    local name="Player"..i
    GD.roster[i]={name=name,online=true}
    GD.bucket.recipes[name:lower()]={[171]={ids=ids,ts=time(),by=name}}
end
local result=GD:GetWorkshopCatalog("","All",nil,false)
assert(#result==1000 and #result[1].crafters==80)
assert(spellCalls==1000 and itemCalls==0,"Resolve metadata once per distinct recipe without item requests")
for _=1,50 do assert(GD:GetWorkshopCatalog("","All",nil,false)==result) end
assert(spellCalls==1000 and itemCalls==0,"Unchanged refreshes reuse the filtered directory")
assert(#GD:GetWorkshopCatalog("Recipe 1001","Alchemy",nil,false)==1)
assert(spellCalls==1000,"Search must not resolve all metadata again")
assert(#GD:GetWorkshopCatalog("","All","Player1",false)==1000)
assert(spellCalls==1000,"Member filtering reuses the recipe index")
for _,player in ipairs(GD.roster) do player.online=false end
assert(#GD:GetWorkshopCatalog("","All",nil,true)==0,"Online changes invalidate the index")
GD.bucket={recipes={}}
assert(#GD:GetWorkshopCatalog("","All",nil,false)==0,"Guild changes clear the cached directory")
print("Recipe performance passed: 80,000 shared entries group into 1,000 recipes, zero offscreen item requests, cached repeat/search/member queries, online and guild invalidation.")
