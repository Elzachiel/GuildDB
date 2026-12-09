local GD = {bucket={}, roster={{name="Alice",online=true},{name="Bob",online=false}}, ForeverRecipes={[100]={171,10},[200]={164,20}}, handlers={}, sent={}}
function time() return 10000000 end
function CreateFrame() return {RegisterEvent=function() end, SetScript=function() end} end
local known = {[100]=true}
function IsPlayerSpell(id) return known[id] end
function GD:RegisterBucket(name) self.bucket[name]={} end
function GD:RegisterRecordHandler(name, fn) self.handlers[name]=fn end
function GD:RegisterHistoryProvider(fn) self.history=fn end
function GD:RegisterEventHandler() end
function GD:QueueUIRefresh() end
function GD:PresenceName() return "Alice" end
function GD:SendRecord(...) self.sent[#self.sent+1]={...} end
function GD:GetSheetItemInfo(item) return item==10 and "Healing potion" or "Iron sword", "icon", 2 end
assert(loadfile("Features/Recipes.lua"))("GuildDB",GD)
assert(loadfile("Features/RecipeSync.lua"))("GuildDB",GD)
GD.ForeverRecipes[999] = {999999,0}
known[999] = true -- unsupported catalog rows must never crash a scan
GD:ScanRecipes()
assert(#GD.bucket.recipes.alice[171].ids==1)
local count=#GD.sent
GD:ScanRecipes()
assert(#GD.sent==count,"Unchanged scans must not rebroadcast")
local apply=GD.handlers.RC
assert(not apply("Alice:171",time()+1,"Bob","100"),"Reject mismatched ownership")
assert(not apply("Bob:171",time(),"Bob","200"),"Reject wrong profession")
assert(not apply("Bob:171",time(),"Bob","100,100"),"Reject duplicates")
assert(not apply("Bob:171",time(),"Bob","100,,101"),"Reject malformed lists")
assert(not apply("Bob:171",time()+61,"Bob","100"),"Reject future snapshots")
assert(apply("Bob:171",time(),"Bob","100"))
assert(not apply("Bob:171",time()-1,"Bob",""),"Reject older replacement")
assert(#GD:GetWorkshopRecipes("potion","All",nil,false)==2)
assert(#GD:GetWorkshopRecipes("","All",nil,true)==1)
assert(#GD:GetWorkshopRecipes("","All","Bob",false)==1)
known[100]=nil
GD:ScanRecipes()
assert(#GD.bucket.recipes.alice[171].ids==0,"Clear unlearned recipes")
assert(#GD:GetWorkshopRecipes("","All",nil,false)==1)
C_Club = {GetGuildClubId=function() return 1 end, GetClubMembers=function() return {1} end,
    GetMemberInfo=function() return {name="Bob",profession1ID=164,profession2ID=171} end}
GD:ReadNativeProfessions()
assert(#GD.nativeProfessions.bob==2)
assert(not GD.bucket.recipes.bob[164],"Native professions must not invent known recipes")
assert(#GD:GetWorkshopCatalog("","All",nil,false,"guild")==1)
assert(#GD:GetWorkshopCatalog("","All",nil,false,"all")==1)
local gaps=GD:GetWorkshopCatalog("","All",nil,false,"gaps")
assert(#gaps==1 and gaps[1].spell==100 and not gaps[1].unconfirmed,"Legacy filter values must not expose unconfirmed recipes")
assert(#GD:GetWorkshopCatalog("","All",nil,true,"guild")==0)
assert(#GD:GetWorkshopCatalog("","All","Bob",false,"all")==1,"Member view must only show confirmed recipes")
local actual = {}
assert(loadfile("Features/RecipeCatalog.lua"))("GuildDB",actual)
for spell, recipe in pairs(actual.ForeverRecipes) do
    assert(GD.RecipeProfessions[recipe[1]],"Every catalog recipe needs a supported profession")
    assert(spell>1000,"Profession-index rows must not enter the recipe catalog")
end
print("Recipe checks passed: ownership, validity, replacement, clearing, scan deduplication, search, member and online filters.")
