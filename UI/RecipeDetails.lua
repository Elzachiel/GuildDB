local _, GD = ...
function GD:GetDataFreshness(stamp)
    if not tonumber(stamp) then return "Unconfirmed" end
    local age=math.max(0,time()-stamp)
    if age<=900 then return "Updated recently" end
    if age<=7*86400 then return "Cached / "..math.max(1,math.floor(age/3600)).."h ago" end
    return "Older cache / "..math.floor(age/86400).."d ago"
end
function GD:GetRecipeMaterialSummary(spell, batches)
    local data=self.RecipeMaterials[spell]
    if not data or #data.reagents==0 then return "Material requirements are not available for this recipe." end
    local rows={}
    for i=1,#data.reagents,2 do
        local item,quantity=data.reagents[i],data.reagents[i+1]*batches
        local name=self:GetSheetItemInfo(item)
        rows[#rows+1]=quantity.." x "..(name or "Item #"..item)
    end
    return table.concat(rows,"\n")
end
function GD:ShowRecipeDetails(entry)
    local bucket=self.bucket
    local rows={entry.name,entry.profession,"", "Materials per craft:",self:GetRecipeMaterialSummary(entry.spell,1),"", "Confirmed guild crafters:"}
    if entry.unconfirmed then rows[#rows+1]="None confirmed. Members may know this without sharing recipes."
    else
        for _,player in ipairs(entry.crafters or {entry.player}) do
            rows[#rows+1]=self:Display(player.name)..(player.online and " / Online" or " / Offline")
        end
        rows[#rows+1]=self:GetDataFreshness(entry.ts)
    end
    self.ShowInputForm("Recipe details", {
        {label="Recipe, materials and crafters",value=table.concat(rows,"\n"),multiline=true,readOnly=true,max=20000},
        {label="Crafts to request (batches)",value="1",max=4},
        {label="Notes for the crafter",value="",max=180},
    },function(values)
        if self.bucket~=bucket or not bucket then return false,"Your guild changed. Open the recipe again." end
        if self:GetSetting("feature:Requests")==false then return false,"Craft requests are disabled for this guild." end
        local quantity=tonumber(values[2])
        if not quantity or quantity%1~=0 or quantity<1 or quantity>999 then return false,"Enter 1 to 999 crafts." end
        local details="Recipe spell: "..entry.spell.." / "..quantity.." craft(s)\n"..tostring(values[3] or "")
        local ok,message=self:PostCraftingRequest(entry.name.." x"..quantity.." crafts",details)
        if ok then self.workshopView="Crafting"; self.activeTab="Requests"; self:RefreshUI() end
        return ok,message
    end,"Post craft request")
end
