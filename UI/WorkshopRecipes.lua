local _, GD = ...
local function button(parent, caption, width, callback)
    local control = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    control:SetSize(width, 26)
    control:SetText(caption)
    control.GuildDBTextOnly = true
    control:SetScript("OnClick", callback)
    GD:StyleButton(control)
    return control
end
local function reset(panel)
    panel.scroll:SetVerticalScroll(0)
    if panel.scroll.GuildDBRefreshing then panel.scroll.GuildDBRefreshPosition=0 end
    GD:RefreshUI()
end
function GD:SetupWorkshopRecipes(panel)
    panel.recipeRows = {}
    panel.recipesToggle = button(panel, "Browse recipes", 136, function()
        panel.recipeMode = not panel.recipeMode
        panel.recipeMember = nil
        reset(panel)
    end)
    panel.recipesToggle:SetPoint("TOPRIGHT", -282, -12)
    panel.allRecipes = button(panel, "Guild recipes", 120, function()
        panel.recipeMember = nil
        reset(panel)
    end)
    panel.allRecipes:SetPoint("RIGHT", panel.recipesToggle, "LEFT", -8, 0)
    panel.allRecipes:Hide()
    panel.emptyAction=button(panel.child,"Clear recipe filters",160,function()
        panel.search:SetText("")
        panel.recipeMember,panel.onlineOnly,panel.profession=nil,false,"All"
        reset(panel)
    end)
    panel.emptyAction:SetPoint("TOPLEFT",12,-76)
    panel.emptyAction:Hide()
    panel.title:SetPoint("TOPRIGHT", -556, -16)
    panel.searchHint:SetText("Search recipes or professions...")
    panel.scroll:HookScript("OnVerticalScroll", function()
        if panel.recipeMode then GD:RefreshWorkshopRecipes(panel, true) end
    end)
end
function GD:SetupCrafterRecipes(panel, row)
    row.recipes = button(row, "Recipes", 82, function()
        panel.recipeMode, panel.recipeMember = true, row.entry.name
        panel.search:SetText("")
        reset(panel)
    end)
    row.recipes:SetPoint("BOTTOMRIGHT", -12, 8)
end
function GD:RefreshWorkshopRecipeControls(panel)
    panel.recipesToggle:SetText(panel.recipeMode and "Crafter directory" or "Browse recipes")
    self:StyleButton(panel.recipesToggle, panel.recipeMode and "primary" or nil)
    panel.allRecipes:SetShown(panel.recipeMode and panel.recipeMember ~= nil)
    self:StyleButton(panel.allRecipes)
    panel.title:SetText(panel.recipeMode and "Guild recipes" or "Guild crafters")
    panel.hint:SetText(panel.recipeMode and "Only recipes confirmed by guild members are shown. Click a recipe for materials and craft requests."
        or "Browse a member's recipes, or search the guild recipe book to find a crafter.")
end
function GD:RefreshWorkshopRecipes(panel, scrollOnly)
    if panel.recipeRendering then return end
    panel.recipeRendering = true
    for _, row in ipairs(panel.rows) do row:Hide() end
    local colors = self:GetAppearanceColors()
    local entries = scrollOnly and panel.recipeEntries or self:GetWorkshopCatalog(panel.search:GetText(), panel.profession, panel.recipeMember, panel.onlineOnly)
    entries = entries or {}
    panel.recipeEntries = entries
    panel.summary:SetText(#entries.." known recipes / "..(panel.recipeMember and self:Display(panel.recipeMember) or "guild recipes"))
    local first = math.max(1, math.min(math.floor(panel.scroll:GetVerticalScroll()/46)+1, math.max(1,#entries-math.ceil(panel.scroll:GetHeight()/46)+1)))
    if scrollOnly and panel.recipeFirst==first and panel.recipePaintEntries==entries and panel.recipePaintRevision==self.itemDataRevision then
        panel.recipeRendering=nil
        return
    end
    panel.recipeFirst,panel.recipePaintEntries,panel.recipePaintRevision=first,entries,self.itemDataRevision
    local last = math.min(#entries, first+math.ceil(panel.scroll:GetHeight()/46)+1)
    local used = 0
    for index=first,last do
        used = used+1
        local entry = entries[index]
        if entry.item and self.GetSheetItemInfo then
            local name,icon,quality=self:GetSheetItemInfo(entry.item)
            if name and entry.name~=name then
                entry.name=name
                if entry.sourceEntry then entry.sourceEntry.name=name end
                if self.recipeDirectoryCache then self.recipeDirectoryCache.namesRevision=(self.recipeDirectoryCache.namesRevision or 0)+1 end
            end
            entry.icon,entry.quality=icon or entry.icon,quality or entry.quality
        end
        local row = panel.recipeRows[used]
        if not row then
            row = CreateFrame("Button", nil, panel.child, "BackdropTemplate")
            row:SetBackdrop({bgFile="Interface/Buttons/WHITE8X8", edgeFile="Interface/Buttons/WHITE8X8", edgeSize=1})
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(24,24)
            row.icon:SetPoint("LEFT",12,0)
            row.title = row:CreateFontString(nil,"OVERLAY","GameFontNormal")
            row.title:SetPoint("TOPLEFT",44,-5)
            row.title:SetPoint("TOPRIGHT",-104,-5)
            row.title:SetJustifyH("LEFT")
            row.title:SetWordWrap(false)
            row.meta = row:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
            row.meta:SetPoint("TOPLEFT",44,-24)
            row.meta:SetPoint("TOPRIGHT",-104,-24)
            row.meta:SetJustifyH("LEFT")
            row.meta:SetWordWrap(false)
            row.whisper = button(row,"Details",82,function()
                GD:ShowRecipeDetails(row.entry)
            end)
            row.whisper:SetPoint("RIGHT",-12,0)
            row:SetScript("OnEnter",function(self)
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                if self.entry.item then GameTooltip:SetHyperlink("item:"..self.entry.item)
                else GameTooltip:SetHyperlink("spell:"..self.entry.spell) end
                if self.entry.unconfirmed then
                    GameTooltip:AddLine("No confirmed guild crafter. Members may know this without sharing recipes.",0.7,0.75,0.8,true)
                else
                    for _, player in ipairs(self.entry.crafters or {self.entry.player}) do
                        GameTooltip:AddLine("Known by "..GD:Display(player.name)..(player.online and " (Online)" or ""),0.8,0.86,0.92)
                    end
                    GameTooltip:AddLine("Shared "..date("%b %d, %H:%M",self.entry.ts),0.5,0.6,0.7)
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave",function() GameTooltip:Hide() end)
            row:SetScript("OnClick",function(self) GD:ShowRecipeDetails(self.entry) end)
            panel.recipeRows[used] = row
        end
        row.entry = entry
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT",0,-(index-1)*46)
        row:SetPoint("RIGHT",panel.child,"RIGHT",0,0)
        row:SetHeight(44)
        self:StyleSurface(row)
        row.icon:SetTexture(entry.icon or "Interface/Icons/INV_Misc_QuestionMark")
        row.title:SetText(entry.name)
        row.title:SetTextColor(self:GetRarityTint(entry.quality))
        local count=entry.crafters and #entry.crafters or 1
        row.meta:SetText(entry.profession.." / "..count..(count==1 and " guild crafter" or " guild crafters"))
        row.meta:SetTextColor(unpack(colors.muted))
        row.whisper:SetEnabled(true)
        self:StyleButton(row.whisper)
        row:Show()
    end
    for index=used+1,#panel.recipeRows do panel.recipeRows[index]:Hide() end
    panel.empty:SetText(not self.bucket and "Join a guild to browse confirmed guild crafters." or "No matching guild-known recipes. Clear your filters, or ask members to update GuildDB to share their learned recipes.")
    panel.empty:SetShown(#entries==0)
    panel.emptyAction:SetShown(#entries==0 and self.bucket~=nil)
    self:StyleEmptyState(panel.empty)
    panel.child:SetHeight(math.max(panel.scroll:GetHeight(),#entries*46,80))
    self:StyleScrollFrame(panel.scroll)
    panel.recipeRendering = nil
end
