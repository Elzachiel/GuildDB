-- Header-button finder only. Deliberately has no slash-command registration.
local _, GD = ...
local titles = { ["Guild Info"] = "About the guild", ["Guild Achievements"] = "Achievements", Events = "Calendar", Requests = "Crafting and groups", Crafters = "Guild crafters" }
local function available(tab)
    return tab ~= "Profiles" and (tab ~= "Recruitment" or GD:CanManage())
        and (tab == "Settings" or GD:GetSetting("feature:" .. tab) ~= false)
end
function GD:FindWorkspaceEntries(query)
    query = tostring(query or ""):lower():match("^%s*(.-)%s*$")
    local entries = {}
    for _, tab in ipairs(self.tabs) do
        local title = titles[tab] or tab
        if available(tab) and (query == "" or (title .. " " .. tab):lower():find(query, 1, true)) then
            entries[#entries + 1] = { title = title, subtitle = "Workspace", tab = tab }
        end
    end
    if available("Guild Info") and (query == "" or ("guild rules"):find(query, 1, true)) then
        entries[#entries + 1] = { title = "Guild rules", subtitle = "Guild Hall", tab = "Guild Info", section = "rules" }
    end
    if query ~= "" and available("Roster") then
        for _, member in ipairs(self.roster or {}) do
            local profile = self:GetProfile(member.name)
            local professions = profile and profile.professions or ""
            if (member.name .. " " .. professions):lower():find(query, 1, true) then
                entries[#entries + 1] = { title = member.name, subtitle = (member.online and "Online" or "Offline") .. (professions ~= "" and (" / " .. professions) or ""), tab = "Roster", member = member.name, online = member.online }
            end
        end
    end
    table.sort(entries, function(a, b)
        if not not a.member ~= not not b.member then return not a.member end
        if a.member and not not a.online ~= not not b.online then return not not a.online end
        return a.title:lower() < b.title:lower()
    end)
    while #entries > 40 do table.remove(entries) end
    return entries
end
local function activate(panel, entry)
    if not entry or not available(entry.tab) then return end
    local info = GD.frame and GD.frame.guildInfo
    local section = entry.section or "info"
    if entry.tab == "Guild Info" and info and info.editing and section ~= (GD.guildInfoSection or "info") then
        panel.hint:SetText("Save or cancel your current guild-page edit first.")
        return
    end
    if entry.tab == "Guild Info" then GD.guildInfoSection = section end
    if entry.member then GD.selectedRosterName = entry.member end
    GD.activeTab = entry.tab
    panel:Hide()
    GD:Open()
end
local function render(panel)
    local colors = GD:GetAppearanceColors()
    GD:StyleSurface(panel, "window")
    GD:StyleScrollFrame(panel.scroll)
    panel.entries = GD:FindWorkspaceEntries(panel.input:GetText())
    panel.selected = math.min(math.max(1, panel.selected or 1), math.max(1, #panel.entries))
    panel.title:SetTextColor(unpack(colors.text))
    panel.hint:SetTextColor(unpack(colors.muted))
    panel.hint:SetText(#panel.entries == 0 and "No matches. Try a name, profession, or page." or "Enter to open / Up and Down to select / Esc to close")
    panel.child:SetWidth(math.max(100, panel.scroll:GetWidth()))
    for index, entry in ipairs(panel.entries) do
        local row = panel.rows[index]
        if not row then
            row = CreateFrame("Button", nil, panel.child)
            row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints()
            row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.title:SetPoint("TOPLEFT", 12, -8); row.title:SetPoint("TOPRIGHT", -12, -8); row.title:SetJustifyH("LEFT"); row.title:SetWordWrap(false)
            row.meta = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.meta:SetPoint("TOPLEFT", 12, -28); row.meta:SetPoint("TOPRIGHT", -12, -28); row.meta:SetJustifyH("LEFT"); row.meta:SetWordWrap(false)
            row:SetScript("OnClick", function(self) activate(panel, self.entry) end)
            panel.rows[index] = row
        end
        row.entry = entry
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -(index - 1) * 55); row:SetPoint("RIGHT", panel.child, "RIGHT", 0, 0); row:SetHeight(50)
        local tint = panel.selected == index and .22 or .04
        row.bg:SetColorTexture(colors.panel[1] + colors.accent[1] * tint, colors.panel[2] + colors.accent[2] * tint, colors.panel[3] + colors.accent[3] * tint, 1)
        row.title:SetText(entry.member and GD:ClassText(entry.title) or GD:Display(entry.title)); row.title:SetTextColor(unpack(colors.text))
        row.meta:SetText(GD:Display(entry.subtitle)); row.meta:SetTextColor(unpack(colors.muted)); row:Show()
    end
    for index = #panel.entries + 1, #panel.rows do panel.rows[index]:Hide() end
    panel.child:SetHeight(math.max(panel.scroll:GetHeight(), #panel.entries * 55))
end
function GD:OpenQuickFind()
    local panel = self.quickFind
    if not panel then
        panel = CreateFrame("Frame", "GuildDBQuickFind", UIParent, "BackdropTemplate")
        panel:SetSize(560, 440); panel:SetPoint("CENTER"); panel:SetFrameStrata("FULLSCREEN_DIALOG"); panel:SetClampedToScreen(true); panel:EnableMouse(true)
        panel:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
        UISpecialFrames = UISpecialFrames or {}; table.insert(UISpecialFrames, "GuildDBQuickFind")
        panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); panel.title:SetPoint("TOPLEFT", 18, -16); panel.title:SetText("Quick find")
        local close = CreateFrame("Button", nil, panel); close:SetPoint("TOPRIGHT", -10, -10); self:StyleCloseButton(close); close:SetScript("OnClick", function() panel:Hide() end)
        panel.input = CreateFrame("EditBox", nil, panel, "BackdropTemplate"); panel.input:SetPoint("TOPLEFT", 18, -48); panel.input:SetPoint("TOPRIGHT", -18, -48); panel.input:SetHeight(30); panel.input:SetAutoFocus(false); panel.input:SetMaxLetters(80); self:StyleEditBox(panel.input)
        self:StyleSearchBox(panel.input, "Find a page, guildmate, or profession...")
        panel.scroll = CreateFrame("ScrollFrame", nil, panel); panel.scroll:SetPoint("TOPLEFT", 18, -92); panel.scroll:SetPoint("BOTTOMRIGHT", -32, 40)
        panel.child = CreateFrame("Frame", nil, panel.scroll); panel.child:SetSize(500, 300); panel.scroll:SetScrollChild(panel.child)
        panel.rows = {}
        panel.hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); panel.hint:SetPoint("BOTTOMLEFT", 18, 14); panel.hint:SetPoint("BOTTOMRIGHT", -18, 14); panel.hint:SetJustifyH("LEFT"); panel.hint:SetWordWrap(false)
        panel.input:SetScript("OnTextChanged", function() panel.selected = 1; panel.scroll:SetVerticalScroll(0); render(panel) end)
        panel.input:SetScript("OnEscapePressed", function() panel:Hide() end)
        panel.input:SetScript("OnEnterPressed", function() activate(panel, panel.entries[panel.selected]) end)
        panel.input:SetScript("OnKeyDown", function(_, key)
            if key == "UP" or key == "DOWN" then
                panel.selected = (panel.selected or 1) + (key == "UP" and -1 or 1); render(panel)
                panel.scroll:SetVerticalScroll(math.max(0, (panel.selected - 1) * 55 - 100))
            end
        end)
        panel:SetScript("OnHide", function() panel.input:ClearFocus() end)
        self.quickFind = panel
    end
    panel:Show(); panel.input:SetText(""); render(panel); panel.input:SetFocus()
    self:FadeIn(panel)
end
