local _, GD = ...
local function button(parent, caption, width, click)
    local item = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    item:SetSize(width, 25)
    item:SetText(caption)
    item.GuildDBTextOnly = true
    item:SetScript("OnClick", click)
    return item
end
local function build(frame)
    local tabs = CreateFrame("Frame", nil, frame.detailPanel)
    tabs:SetPoint("TOPLEFT", 14, -136)
    tabs:SetPoint("TOPRIGHT", -14, -136)
    tabs:SetHeight(25)
    tabs.buttons, tabs.rows = {}, {}
    for index, name in ipairs({ "Info", "Gear", "Access", "Alts" }) do
        local item = button(tabs, name == "Access" and "Attunements" or name, 56, function() frame.memberSheetTab = name; GD:RefreshUI() end)
        item:SetPoint("TOPLEFT", (index - 1) * 59, 0)
        tabs.buttons[name] = item
    end
    tabs.scroll = CreateFrame("ScrollFrame", nil, frame.detailPanel)
    tabs.scroll:SetPoint("TOPLEFT", 14, -174)
    tabs.scroll:SetPoint("BOTTOMRIGHT", -28, 112)
    tabs.child = CreateFrame("Frame", nil, tabs.scroll)
    tabs.child:SetSize(220, 100)
    tabs.scroll:SetScrollChild(tabs.child)
    tabs.scroll:SetScript("OnSizeChanged", function(_, width) tabs.child:SetWidth(math.max(100, width)) end)
    GD:StyleScrollFrame(tabs.scroll)
    tabs.summary = tabs.child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tabs.summary:SetPoint("TOPLEFT", 0, -2)
    tabs.summary:SetPoint("TOPRIGHT", 0, -2)
    tabs.summary:SetJustifyH("LEFT")
    tabs.summary:SetWordWrap(true)
    tabs.update = button(frame.detailPanel, "Update mine", 110, function() GD:PublishCharacterSheet(true); GD:RefreshUI() end)
    tabs.update:SetPoint("TOPLEFT", 14, -171)
    tabs.declare = button(frame.detailPanel, "Attunements", 110, function()
        local declarations = GD.bucket and GD.bucket.attunementDeclarations[GD:PresenceName()] or {}
        local fields = {}
        for position, index in ipairs(GD.VisibleCharacterAttunements) do
            fields[position] = { label = index == 1 and "Onyxia's Lair" or GD.CharacterAttunements[index], value = declarations[index] == true and "Attuned (self-reported)" or declarations[index] == "not" and "Not attuned (self-reported)" or "Unknown", options = { "Unknown", "Attuned (self-reported)", "Not attuned (self-reported)" } }
        end
        GD.ShowInputForm("Your attunements / self-reported", fields, function(values)
            local selected = {}
            for index, name in ipairs(GD.CharacterAttunements) do selected[name] = declarations[index] == "not" and "not" or declarations[index] == true end
            for position, index in ipairs(GD.VisibleCharacterAttunements) do selected[GD.CharacterAttunements[index]] = values[position] == "Not attuned (self-reported)" and "not" or values[position] == "Attuned (self-reported)" end
            return GD:SetCharacterAttunements(selected)
        end)
    end)
    tabs.declare:SetPoint("TOPRIGHT", -14, -171)
    frame.memberTabs = tabs
    return tabs
end
function GD:HideMemberTabs(frame)
    local tabs = frame.memberTabs
    if not tabs then return end
    tabs:Hide(); tabs.scroll:Hide(); tabs.update:Hide(); tabs.declare:Hide()
end
function GD:RefreshMemberTabs(frame, name)
    if not name then self:HideMemberTabs(frame); return end
    local tabs = frame.memberTabs or build(frame)
    tabs:Show()
    local active, colors = frame.memberSheetTab or "Info", self:GetAppearanceColors()
    local changed = tabs.lastName ~= name or tabs.lastTab ~= active
    if changed then
        tabs.scroll:SetVerticalScroll(0)
        if tabs.scroll.GuildDBRefreshing then tabs.scroll.GuildDBRefreshPosition = 0 end
    end
    tabs.lastName, tabs.lastTab = name, active
    for caption, item in pairs(tabs.buttons) do self:StyleButton(item, caption == active and "primary" or nil) end
    local available = math.max(224, frame.detailPanel:GetWidth() - 28 - 18)
    local weights, tabLeft = { .18, .18, .42, .22 }, 0
    for index, caption in ipairs({ "Info", "Gear", "Access", "Alts" }) do
        local tabWidth = available * weights[index]
        tabs.buttons[caption]:ClearAllPoints()
        tabs.buttons[caption]:SetPoint("TOPLEFT", tabLeft, 0)
        tabs.buttons[caption]:SetWidth(tabWidth)
        tabLeft = tabLeft + tabWidth + 6
    end
    local own = name:lower() == self:PresenceName():lower()
    local ownSnapshot = own and (active == "Gear" or active == "Access")
    local inspectable = not own and active == "Gear"
    if not own and active=="Access" and self.RequestAttunementProgress then self:RequestAttunementProgress(name) end
    if not own and (active=="Gear" or active=="Access") and self.RequestMemberSheet then self:RequestMemberSheet(name) end
    if inspectable and self.RequestGearInspect then self:RequestGearInspect(name, true) end
    local inspectStatus = self.GetGearInspectStatus and self:GetGearInspectStatus(name)
    tabs.update:SetShown(ownSnapshot)
    tabs.declare:SetShown(own and active == "Access")
    self:StyleButton(tabs.update)
    self:StyleButton(tabs.declare)
    if active == "Info" then
        tabs.scroll:Hide()
        frame.detailScroll:SetPoint("TOPLEFT", 10, -174)
        return
    end
    frame.detailScroll:Hide()
    if frame.rosterProfessionPanel then frame.rosterProfessionPanel:Hide(); frame.rosterProfileFooter:Hide() end
    frame.detailBody:Hide()
    tabs.scroll:Show()
    tabs.scroll:ClearAllPoints()
    tabs.scroll:SetPoint("TOPLEFT", 14, ownSnapshot and -208 or -174)
    tabs.scroll:SetPoint("BOTTOMRIGHT", -28, 112)
    tabs.child:SetWidth(math.max(100, tabs.scroll:GetWidth()))
    self:StyleScrollFrame(tabs.scroll)
    local snapshot, entries = self:GetCharacterSheet(name), {}
    local summary = snapshot and ("Shared / " .. date("%b %d, %H:%M", snapshot.ts)) or "No shared data yet."
    if active == "Gear" then
        local source
        if self.GetMemberGear then snapshot, source = self:GetMemberGear(name) end
        summary = snapshot and ((source == "inspect" and "Inspected / " or "Shared / ") .. date("%b %d, %H:%M", snapshot.ts)) or "Waiting for nearby equipment."
        if snapshot and snapshot.partial then summary = summary .. " / partial" end
        if snapshot and self.GetDataFreshness then summary=summary.." / "..self:GetDataFreshness(snapshot.ts) end
        if inspectStatus and not own and (not snapshot or inspectStatus:find("Inspecting", 1, true)) then summary = summary .. "\n" .. inspectStatus end
        for slot, caption in ipairs(self.EquipmentSlots) do
            -- Cosmetic slots stay in the snapshot format, not in the gear view.
            if slot ~= 4 and slot ~= 19 then
                local item = snapshot and snapshot.gear[slot]
                local itemName, icon, quality, loading
                if item and item:match("^item:") then itemName, icon, quality, loading = self:GetSheetItemInfo(item) end
                entries[#entries + 1] = { title = caption, text = itemName or (item == "-" and "Empty when scanned" or item and item:match("^item:") and (loading and "Loading item details..." or "Item details unavailable") or "Not observed"), item = item and item:match("^item:") and item or nil, icon = icon, quality = quality }
                local enchant=self.GetGearEnchant and self:GetGearEnchant(item,slot)
                if enchant then entries[#entries].enchant=enchant end
            end
        end
    elseif active == "Access" then
        summary = "Attunements\n" .. summary
        for _, index in ipairs(self.VisibleCharacterAttunements) do
            local caption = index == 1 and "Onyxia's Lair" or self.CharacterAttunements[index]
            local state = snapshot and snapshot.attunements:sub(index, index)
            local itemEvidence = index == 1 and snapshot and snapshot.keys:sub(1, 1) == "1"
            local attuned = state == "q" or state == "m" or itemEvidence
            local detail = state == "q" and "Quest completion detected" or itemEvidence and "Drakefire Amulet detected" or state == "m" and "Self-reported" or state == "n" and "Self-reported" or "No confirmed status shared"
            local progress=index==1 and self.GetAttunementProgress and self:GetAttunementProgress(name)
            local label=attuned and "Attuned" or state=="n" and "Not Attuned" or "Unknown"
            local tint=attuned and {0.30,0.85,0.45} or state=="n" and {1,0.32,0.32} or colors.muted
            if progress then
                local final=progress.states and progress.states:sub(-1)
                if not attuned and final=="1" then
                    label,detail,tint="Attuned","Final quest completed",{0.30,0.85,0.45}
                elseif not attuned and final=="0" then
                    label=progress.done>0 and "Not Attuned / In progress" or "Not Attuned"
                    detail=progress.done>0 and "Quest chain in progress" or "Final quest not completed"
                    tint={1,0.32,0.32}
                elseif not attuned and state~="n" and progress.done>0 then
                    label,detail,tint="In progress","Final step not confirmed",{1,0.83,0.22}
                end
                detail=detail.."\nSteps: "..progress.done.." / "..progress.total.." completed"
                if progress.unknown>0 then detail=detail.." ("..progress.unknown.." unconfirmed)" end
            else detail=detail.."\nSteps: not shared yet" end
            entries[#entries + 1] = { title = caption, text = label=="Attuned" and label or label .. "\n" .. detail,
                icon = index == 1 and "Interface/Icons/INV_Misc_Head_Dragon_01" or nil,
                tint = tint }
        end
        for index, entry in ipairs(self.CharacterKeys) do
            -- The amulet is Onyxia attunement evidence, not a separate door key.
            -- Preserve its snapshot slot so existing shared records stay valid.
            if entry.item ~= 16309 then
                local state = snapshot and snapshot.keys:sub(index, index)
                local _, icon, quality = self:GetSheetItemInfo("item:" .. entry.item)
                entries[#entries + 1] = { title = entry.name, text = state == "1" and "Has Key" or state == "0" and "No Key" or "Unknown", item = "item:" .. entry.item, icon = icon, quality = quality,
                    tint = state == "1" and {0.30, 0.85, 0.45} or state == "0" and {1, 0.32, 0.32} or colors.muted }
            end
        end
    else
        summary = "Declared alts"
        for _, alt in ipairs(self:GetCharacterAlts(name)) do
            entries[#entries + 1] = { title = alt.name, text = alt.member and (alt.member.online and "Online / click to open profile" or "Offline / click to open profile") or "Not found in this guild roster", target = alt.member and alt.member.name }
        end
        if #entries == 0 then summary = summary .. "\n\nNo alts listed. Members can add names, separated by commas, through Edit my profile." end
    end
    tabs.summary:SetText(summary)
    if active=="Access" and snapshot and self.GetDataFreshness then tabs.summary:SetText(summary.." / "..self:GetDataFreshness(snapshot.ts)) end
    tabs.summary:SetTextColor(unpack(colors.muted))
    local y = tabs.summary:GetStringHeight() + 14
    for index, entry in ipairs(entries) do
        local row = tabs.rows[index]
        if not row then
            row = CreateFrame("Button", nil, tabs.child, "BackdropTemplate")
            row:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetPoint("TOPLEFT", 8, -8)
            row.icon:SetSize(28, 28)
            row.iconBorder = row:CreateTexture(nil, "BACKGROUND")
            row.iconBorder:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -1, 1)
            row.iconBorder:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 1, -1)
            row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            row.title:SetPoint("TOPLEFT", 30, -3)
            row.title:SetPoint("TOPRIGHT", 0, -3)
            row.title:SetJustifyH("LEFT")
            row.title:SetWordWrap(true)
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.text:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
            row.text:SetPoint("RIGHT", 0, 0)
            row.text:SetJustifyH("LEFT")
            row.text:SetWordWrap(true)
            row:SetScript("OnEnter", function(self)
                if self.entry.item and GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(self.entry.item); GameTooltip:Show() end
            end)
            row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            row:SetScript("OnClick", function(self)
                if self.entry.target then GD.selectedRosterName = self.entry.target; GD:RefreshUI() end
            end)
            tabs.rows[index] = row
        end
        row.entry = entry
        self:StyleSurface(row)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("RIGHT", tabs.child, "RIGHT", 0, 0)
        row.icon:SetTexture(entry.icon or "Interface/Icons/INV_Misc_QuestionMark")
        local hasIcon = entry.item ~= nil or entry.icon ~= nil
        row.icon:SetShown(hasIcon)
        row.iconBorder:SetShown(hasIcon)
        row.iconBorder:SetColorTexture(self:GetRarityTint(entry.quality))
        row.title:ClearAllPoints()
        row.title:SetPoint("TOPLEFT", hasIcon and 44 or 10, -8)
        row.title:SetPoint("TOPRIGHT", -10, -8)
        row.title:SetText(entry.target and self:ClassText(entry.title) or self:Display(entry.title))
        if active == "Access" and entry.item then row.title:SetTextColor(self:GetRarityTint(entry.quality))
        else row.title:SetTextColor(unpack(colors.text)) end
        row.text:SetText(self:Display(entry.text))
        if entry.enchant then row.text:SetText(self:Display(entry.text).."\n"..entry.enchant) end
        if entry.tint then row.text:SetTextColor(unpack(entry.tint))
        elseif entry.item then row.text:SetTextColor(self:GetRarityTint(entry.quality))
        else row.text:SetTextColor(unpack(colors.text)) end
        row:SetHeight(math.max(48, row.title:GetStringHeight() + row.text:GetStringHeight() + 20))
        row:Show()
        y = y + row:GetHeight() + 8
    end
    for index = #entries + 1, #tabs.rows do tabs.rows[index]:Hide() end
    tabs.child:SetHeight(math.max(tabs.scroll:GetHeight(), y))
    if changed and self.FadeIn then self:FadeIn(tabs.scroll) end
end
