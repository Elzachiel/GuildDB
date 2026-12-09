local GD={bucket={},RecipeMaterials={[100]={makes=2,reagents={10,3,20,2}}},activeTab="Crafters"}
function time() return 1000000 end
function GD:GetSheetItemInfo(id) return "Material "..id end
function GD:Display(value) return value end
function GD:GetSetting() return true end
function GD:RefreshUI() end
function GD:PostCraftingRequest(item,notes) self.posted={item,notes};return true end
GD.ShowInputForm=function(title,fields,accept,label) GD.form={fields=fields,accept=accept,label=label} end
assert(loadfile("UI/RecipeDetails.lua"))("GuildDB",GD)
assert(GD:GetRecipeMaterialSummary(100,2)=="6 x Material 10\n4 x Material 20")
assert(GD:GetDataFreshness(nil)=="Unconfirmed")
assert(GD:GetDataFreshness(time()-20)=="Updated recently")
assert(GD:GetDataFreshness(time()-3600):find("Cached",1,true))
local entry={name="Potion",profession="Alchemy",spell=100,unconfirmed=true}
GD:ShowRecipeDetails(entry)
assert(GD.form.fields[1].value:find("3 x Material 10",1,true))
assert(not GD.posted,"Opening details must not post a request")
assert(not GD.form.accept({"", "0", ""}))
assert(GD.form.accept({"","3","Have materials"}))
assert(GD.posted[1]=="Potion x3 crafts" and GD.posted[2]:find("Have materials",1,true))
assert(GD.activeTab=="Requests" and GD.workshopView=="Crafting")
GD:ShowRecipeDetails(entry)
GD.bucket={}
assert(not GD.form.accept({"","1",""}),"Reject guild switch while form is open")
print("Recipe details passed: material quantities, freshness, prefilled craft requests, validation, explicit posting and guild-switch guard.")
