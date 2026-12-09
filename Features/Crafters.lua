-- Workshop directory, using only professions members have shared in profiles.
local _, GD = ...
local professionIcons={Alchemy="Trade_Alchemy",Blacksmithing="Trade_BlackSmithing",Enchanting="Trade_Engraving",Engineering="Trade_Engineering",Herbalism="Trade_Herbalism",Leatherworking="Trade_LeatherWorking",Mining="Trade_Mining",Skinning="INV_Misc_Pelt_Wolf_01",Tailoring="Trade_Tailoring",Cooking="INV_Misc_Food_15",Fishing="Trade_Fishing",["First Aid"]="Spell_Holy_SealOfSacrifice"}
local professionGroups={Alchemy=1,Blacksmithing=1,Enchanting=1,Engineering=1,Leatherworking=1,Tailoring=1,Herbalism=2,Mining=2,Skinning=2,Cooking=3,["First Aid"]=3,Fishing=3}
GD:RegisterTab("Crafters", function() return "" end)

function GD:GetCrafterDirectory(query, profession, onlineOnly)
    if not self.bucket then return {}, {} end
    query = tostring(query or ""):lower():match("^%s*(.-)%s*$")
    local result, coverage = {}, {}
    for _, member in ipairs(self.roster or {}) do
        local profile = self:GetProfile(member.name)
        local professions = self:GetProfileProfessionList(profile and profile.professions)
        local seen = {}
        for _, entry in ipairs(professions) do seen[entry.name] = true end
        for _, line in ipairs(self.nativeProfessions and self.nativeProfessions[member.name:lower()] or {}) do
            local name = self.RecipeProfessions[line]
            if name and not seen[name] then
                professions[#professions+1] = {name=name, rank="(guild roster; recipes unconfirmed)"}
                seen[name] = true
            end
        end
        for line, record in pairs(self.bucket.recipes and self.bucket.recipes[member.name:lower()] or {}) do
            local name = self.RecipeProfessions and self.RecipeProfessions[line]
            if name and #record.ids > 0 and record.ts >= time()-30*86400 and not seen[name] then
                professions[#professions+1] = {name=name, rank="/ "..#record.ids.." recipes"}
                seen[name] = true
            end
        end
        local words, selected = {}, profession == nil or profession == "All"
        for _, entry in ipairs(professions) do
            words[#words + 1] = entry.name .. " " .. entry.rank
            coverage[entry.name] = (coverage[entry.name] or 0) + 1
            if entry.name == profession then selected = true end
        end
        local text = table.concat(words, " / ")
        if #professions > 0 and selected and (not onlineOnly or member.online)
            and (query == "" or (member.name .. " " .. text):lower():find(query, 1, true)) then
            result[#result + 1] = { name = member.name, online = member.online,
                classFile = member.classFile, professions = text, zone = member.zone or "Unknown location" }
        end
    end
    table.sort(result, function(a, b)
        if not not a.online ~= not not b.online then return not not a.online end
        return a.name:lower() < b.name:lower()
    end)
    return result, coverage
end

local function text(parent, font)
    local item = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    item:SetJustifyH("LEFT")
    item:SetWordWrap(false)
    return item
end
local function button(parent, caption, width, callback)
    local item = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    item:SetSize(width, 26)
    item:SetText(caption)
    item.GuildDBTextOnly = true
    item:SetScript("OnClick", callback)
    GD:StyleButton(item)
    return item
end
local function build(frame)
    local panel = CreateFrame("Frame", nil, frame.detailPanel)
    panel:SetAllPoints()
    panel.rows, panel.professionButtons, panel.profession = {}, {}, "All"
    panel.recipeMode=true
    panel.title = text(panel, "GameFontNormalLarge")
    panel.title:SetPoint("TOPLEFT", 190, -16)
    panel.title:SetText("Made by your guild")
    panel.summary = text(panel)
    panel.summary:SetPoint("TOPLEFT", 190, -44)
    panel.summary:SetPoint("TOPRIGHT", -288, -44)
    panel.summary:SetHeight(18)
    panel.search = CreateFrame("EditBox", nil, panel, "BackdropTemplate")
    panel.search:SetPoint("TOPLEFT", 190, -76)
    panel.search:SetPoint("TOPRIGHT", -418, -76)
    panel.search:SetHeight(28)
    panel.search:SetAutoFocus(false)
    panel.search:SetMaxLetters(80)
    GD:StyleEditBox(panel.search)
    panel.searchHint = text(panel.search)
    panel.searchHint:SetPoint("LEFT", 10, 0)
    panel.searchHint:SetText("Search members or professions...")
    panel.search:SetScript("OnEditFocusGained", function() panel.searchHint:Hide() end)
    panel.search:SetScript("OnEditFocusLost", function() panel.searchHint:SetShown(panel.search:GetText() == "") end)
    panel.search:SetScript("OnTextChanged", function()
        if panel:IsShown() then GD:RefreshUI() end
    end)
    panel.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    panel.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    panel.online = button(panel, "Everyone", 120, function()
        panel.onlineOnly = not panel.onlineOnly
        GD:RefreshUI()
    end)
    panel.online:SetPoint("TOPRIGHT", -282, -76)
    panel.hint = text(panel)
    panel.hint:SetPoint("BOTTOMLEFT", 190, 16)
    panel.hint:SetPoint("BOTTOMRIGHT", -282, 16)
    panel.hint:SetText("Search by member or profession. Ranks are shared profile data, not a guarantee of known recipes.")
    panel.scroll = CreateFrame("ScrollFrame", nil, panel)
    panel.scroll:SetPoint("TOPLEFT", 190, -116)
    panel.scroll:SetPoint("BOTTOMRIGHT", -298, 46)
    panel.child = CreateFrame("Frame", nil, panel.scroll)
    panel.child:SetSize(100, 100)
    panel.scroll:SetScrollChild(panel.child)
    panel.scroll:SetScript("OnSizeChanged", function(_, width) panel.child:SetWidth(math.max(100, width)) end)
    panel.scroll:HookScript("OnVerticalScroll",function()
        if panel:IsShown() and not panel.recipeMode and not panel.rendering then GD:RefreshCrafters() end
    end)
    GD:StyleScrollFrame(panel.scroll)
    panel.empty = text(panel.child)
    panel.empty:SetPoint("TOPLEFT", 12, -12)
    panel.empty:SetPoint("TOPRIGHT", -12, -12)
    panel.empty:SetWordWrap(true)
    frame.crafters = panel
    if GD.SetupWorkshopRecipes then GD:SetupWorkshopRecipes(panel) end
    if GD.SetupArtisanOrders then GD:SetupArtisanOrders(panel) end
    panel.professionTitle=text(panel,"GameFontNormal")
    panel.professionTitle:SetPoint("TOPLEFT",16,-18)
    panel.professionTitle:SetText("Professions")
    return panel
end

function GD:RefreshCrafters()
    local frame = self.frame
    local panel = frame.crafters or build(frame)
    if panel.rendering then return end
    panel.rendering=true
    for _, element in ipairs({ frame.detailScroll, frame.detailTitle, frame.detailMeta, frame.detailRule, frame.footer }) do element:Hide() end
    panel:Show()
    local colors = self:GetAppearanceColors()
    if panel.professionTitle then panel.professionTitle:SetTextColor(unpack(colors.text)) end
    if self.RefreshArtisanOrders then self:RefreshArtisanOrders(panel) end
    local entries, coverage = self:GetCrafterDirectory(panel.search:GetText(), panel.profession, panel.onlineOnly)
    if self.RecipeProfessions then
        for _, member in ipairs(self.roster or {}) do
            for line, record in pairs(self.bucket and self.bucket.recipes[member.name:lower()] or {}) do
                local name = self.RecipeProfessions[line]
                if name and #record.ids > 0 then coverage[name] = coverage[name] or 1 end
            end
        end
    end
    local choices = { "All" }
    for name in pairs(professionGroups) do coverage[name]=coverage[name] or 0 end
    for name in pairs(coverage) do choices[#choices + 1] = name end
    table.sort(choices, function(a, b)
        if a=="All" then return b~="All" end
        if b=="All" then return false end
        local ga,gb=professionGroups[a] or 4,professionGroups[b] or 4
        if ga~=gb then return ga<gb end
        return a<b
    end)
    if panel.profession ~= "All" and not coverage[panel.profession] then
        panel.profession = "All"
        entries = self:GetCrafterDirectory(panel.search:GetText(), nil, panel.onlineOnly)
    end
    panel.title:SetTextColor(unpack(colors.text))
    panel.summary:SetText(#entries .. " crafters shown / " .. math.max(0, #choices - 1) .. " professions")
    panel.summary:SetTextColor(unpack(colors.muted))
    panel.hint:SetTextColor(unpack(colors.muted))
    panel.searchHint:SetTextColor(unpack(colors.muted))
    panel.searchHint:SetShown(panel.search:GetText() == "" and not panel.search:HasFocus())
    panel.online:SetText(panel.onlineOnly and "Online only" or "Everyone")
    self:StyleButton(panel.online, panel.onlineOnly and "primary" or nil)
    local professionY,lastGroup=60,nil
    panel.professionHeadings=panel.professionHeadings or {}
    for _,heading in pairs(panel.professionHeadings) do heading:Hide() end
    for i, profession in ipairs(choices) do
        local group=professionGroups[profession] or 4
        if profession~="All" and group~=lastGroup then
            local heading=panel.professionHeadings[group]
            if not heading then heading=text(panel);panel.professionHeadings[group]=heading end
            heading:ClearAllPoints()
            heading:SetPoint("TOPLEFT",18,-professionY)
            heading:SetText(({"Crafting","Gathering","Secondary","Other"})[group])
            heading:SetTextColor(unpack(colors.muted))
            heading:Show()
            professionY=professionY+18
            lastGroup=group
        end
        local item = panel.professionButtons[i]
        if not item then
            item = button(panel, "", 158, function(self)
                panel.profession = self.profession
                panel.scroll:SetVerticalScroll(0)
                if panel.scroll.GuildDBRefreshing then panel.scroll.GuildDBRefreshPosition = 0 end
                GD:RefreshUI()
            end)
            panel.professionButtons[i] = item
        end
        item.profession = profession
        item:ClearAllPoints()
        item:SetPoint("TOPLEFT", 16, -professionY)
        item:SetHeight(24)
        professionY=professionY+26
        item:SetText(profession .. (coverage[profession] and (" / " .. coverage[profession]) or ""))
        self:StyleButton(item, panel.profession == profession and "primary" or nil)
        if not item.professionIcon then
            item.professionIcon=item:CreateTexture(nil,"ARTWORK")
            item.professionIcon:SetSize(20,20)
            item.professionIcon:SetPoint("LEFT",6,0)
        end
        item.professionIcon:SetTexture("Interface/Icons/"..(professionIcons[profession] or "INV_Misc_Book_09"))
        local caption=item:GetFontString()
        if caption then
            caption:ClearAllPoints()
            caption:SetPoint("LEFT",32,0)
            caption:SetPoint("RIGHT",-6,0)
            caption:SetJustifyH("LEFT")
            if profession=="All" then caption:SetText("All professions") end
        end
        item:Show()
    end
    for i = #choices + 1, #panel.professionButtons do panel.professionButtons[i]:Hide() end
    panel.child:SetWidth(math.max(100, panel.scroll:GetWidth()))
    if self.RefreshWorkshopRecipes then
        self:RefreshWorkshopRecipeControls(panel)
        if panel.recipeMode then self:RefreshWorkshopRecipes(panel); panel.rendering=nil; return end
        for _, row in ipairs(panel.recipeRows or {}) do row:Hide() end
        if panel.emptyAction then panel.emptyAction:Hide() end
    end
    local first=math.max(1,math.min(math.floor(panel.scroll:GetVerticalScroll()/96)+1,math.max(1,#entries-math.ceil(panel.scroll:GetHeight()/96)+1)))
    local used=0
    for index=first,math.min(#entries,first+math.ceil(panel.scroll:GetHeight()/96)+1) do
        used=used+1
        local entry=entries[index]
        local row = panel.rows[used]
        if not row then
            row = CreateFrame("Frame", nil, panel.child, "BackdropTemplate")
            row:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
            row.name, row.professions, row.status = text(row, "GameFontNormal"), text(row), text(row)
            row.name:SetPoint("TOPLEFT", 12, -12)
            row.name:SetPoint("TOPRIGHT", -200, -12)
            row.professions:SetPoint("TOPLEFT", 12, -36)
            row.professions:SetPoint("TOPRIGHT", -12, -36)
            row.status:SetPoint("TOPLEFT", 12, -60)
            row.status:SetPoint("TOPRIGHT", -12, -60)
            row.profile = button(row, "Profile", 76, function()
                GD.selectedRosterName = row.entry.name
                GD.activeTab = "Roster"
                GD:RefreshUI()
            end)
            row.profile:SetPoint("TOPRIGHT", -12, -8)
            row.whisper = button(row, "Whisper", 82, function()
                if ChatFrame_SendTell then ChatFrame_SendTell(row.entry.name) end
            end)
            row.whisper:SetPoint("RIGHT", row.profile, "LEFT", -8, 0)
            if GD.SetupCrafterRecipes then GD:SetupCrafterRecipes(panel, row) end
            panel.rows[used] = row
        end
        row.entry = entry
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(index - 1) * 96)
        row:SetPoint("RIGHT", panel.child, "RIGHT", 0, 0)
        row:SetHeight(88)
        self:StyleSurface(row)
        row.name:SetText(self:Display(entry.name))
        row.name:SetTextColor(self:GetClassTint(entry.classFile))
        row.professions:SetText(self:Display(entry.professions))
        row.professions:SetTextColor(unpack(colors.accent))
        row.status:SetText(entry.online and ("Online / " .. self:Display(entry.zone)) or "Offline / leave a message later")
        row.status:SetTextColor(unpack(colors.muted))
        row.whisper:SetEnabled(not not entry.online)
        row.profile:SetEnabled(self:GetSetting("feature:Roster") ~= false)
        self:StyleButton(row.whisper, entry.online and "primary" or nil)
        self:StyleButton(row.profile)
        row:Show()
    end
    for i = used + 1, #panel.rows do panel.rows[i]:Hide() end
    panel.empty:SetText(not self.bucket and "Join a guild to browse shared professions." or "No matching crafters. Clear your filters, or choose Browse recipes to see guild-known recipes. Guild-roster professions appear automatically when available.")
    self:StyleEmptyState(panel.empty)
    panel.empty:SetShown(#entries == 0)
    panel.child:SetHeight(math.max(panel.scroll:GetHeight(), #entries * 96, 80))
    self:StyleScrollFrame(panel.scroll)
    panel.rendering=nil
end
