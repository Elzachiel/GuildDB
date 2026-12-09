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
    panel.recipesToggle:SetPoint("TOPRIGHT", -16, -12)
    panel.allRecipes = button(panel, "All members", 120, function()
        panel.recipeMember = nil
        reset(panel)
    end)
    panel.allRecipes:SetPoint("RIGHT", panel.recipesToggle, "LEFT", -8, 0)
    panel.allRecipes:Hide()
    panel.catalogFilter = button(panel, "Guild known", 150, function()
        local nextMode = {guild="all", all="gaps", gaps="guild"}
        panel.catalogMode=nextMode[panel.catalogMode or "guild"]
        reset(panel)
    end)
    panel.catalogFilter:SetPoint("TOPRIGHT", -16, -42)
    panel.catalogFilter:Hide()
    panel.summary:SetPoint("TOPRIGHT", -180, -44)
    panel.emptyAction=button(panel.child,"Browse all recipes",160,function()
        panel.search:SetText("")
        panel.recipeMember,panel.onlineOnly,panel.profession,panel.catalogMode=nil,false,"All","all"
        reset(panel)
    end)
    panel.emptyAction:SetPoint("TOPLEFT",12,-76)
    panel.emptyAction:Hide()
    panel.title:SetPoint("TOPRIGHT", -300, -16)
    panel.searchHint:SetText("Search members, professions or recipes...")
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
    panel.catalogFilter:SetShown(panel.recipeMode and panel.recipeMember==nil)
    local captions={guild="Guild known", all="All recipes", gaps="Unconfirmed recipes"}
    panel.catalogFilter:SetText(captions[panel.catalogMode or "guild"])
    self:StyleButton(panel.catalogFilter)
    panel.title:SetText(panel.recipeMode and "Guild recipe book" or "Made by your guild")
    panel.hint:SetText(panel.recipeMode and "Guild known / All recipes / Unconfirmed recipes. Guild-roster professions do not confirm individual recipes."
        or "Browse a member's recipes, or search the guild recipe book to find a crafter.")
end
function GD:RefreshWorkshopRecipes(panel, scrollOnly)
    if panel.recipeRendering then return end
    panel.recipeRendering = true
    for _, row in ipairs(panel.rows) do row:Hide() end
    local colors = self:GetAppearanceColors()
    local entries = scrollOnly and panel.recipeEntries or self:GetWorkshopCatalog(panel.search:GetText(), panel.profession, panel.recipeMember, panel.onlineOnly, panel.catalogMode or "guild")
    entries = entries or {}
    panel.recipeEntries = entries
    panel.summary:SetText(#entries.." recipes / "..(panel.recipeMember and self:Display(panel.recipeMember) or "guild catalog"))
    local first = math.max(1, math.min(math.floor(panel.scroll:GetVerticalScroll()/66)+1, math.max(1,#entries-math.ceil(panel.scroll:GetHeight()/66)+1)))
    local last = math.min(#entries, first+math.ceil(panel.scroll:GetHeight()/66)+1)
    local used = 0
    for index=first,last do
        used = used+1
        local entry = entries[index]
        local row = panel.recipeRows[used]
        if not row then
            row = CreateFrame("Button", nil, panel.child, "BackdropTemplate")
            row:SetBackdrop({bgFile="Interface/Buttons/WHITE8X8", edgeFile="Interface/Buttons/WHITE8X8", edgeSize=1})
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(32,32)
            row.icon:SetPoint("LEFT",12,0)
            row.title = row:CreateFontString(nil,"OVERLAY","GameFontNormal")
            row.title:SetPoint("TOPLEFT",56,-10)
            row.title:SetPoint("TOPRIGHT",-112,-10)
            row.title:SetJustifyH("LEFT")
            row.title:SetWordWrap(false)
            row.meta = row:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
            row.meta:SetPoint("TOPLEFT",56,-32)
            row.meta:SetPoint("TOPRIGHT",-112,-32)
            row.meta:SetJustifyH("LEFT")
            row.meta:SetWordWrap(false)
            row.whisper = button(row,"Whisper",82,function()
                if ChatFrame_SendTell then ChatFrame_SendTell(row.entry.player.name) end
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
        row:SetPoint("TOPLEFT",0,-(index-1)*66)
        row:SetPoint("RIGHT",panel.child,"RIGHT",0,0)
        row:SetHeight(60)
        self:StyleSurface(row)
        row.icon:SetTexture(entry.icon or "Interface/Icons/INV_Misc_QuestionMark")
        row.title:SetText(entry.name)
        row.title:SetTextColor(self:GetRarityTint(entry.quality))
        if entry.unconfirmed then row.meta:SetText(entry.profession.." / No confirmed guild crafter")
        else row.meta:SetText(self:ClassText(self:Display(entry.player.name),entry.player.classFile).." / "..entry.profession..(entry.crafters and #entry.crafters>1 and " / +"..(#entry.crafters-1).." crafters" or "")..(entry.player.online and " / Online" or " / Offline")) end
        row.meta:SetTextColor(unpack(colors.muted))
        row.whisper:SetEnabled(not not entry.player.online)
        self:StyleButton(row.whisper)
        row:Show()
    end
    for index=used+1,#panel.recipeRows do panel.recipeRows[index]:Hide() end
    panel.empty:SetText(not self.bucket and "Join a guild to browse confirmed guild crafters." or "No matching shared recipes. Browse all recipes below, or ask members to update GuildDB to share their learned recipes.")
    panel.empty:SetShown(#entries==0)
    panel.emptyAction:SetShown(#entries==0 and self.bucket~=nil)
    self:StyleEmptyState(panel.empty)
    panel.child:SetHeight(math.max(panel.scroll:GetHeight(),#entries*66,80))
    self:StyleScrollFrame(panel.scroll)
    panel.recipeRendering = nil
end
