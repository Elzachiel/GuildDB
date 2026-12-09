-- Live guild company, sharing Home's existing recent-members card.
local _, GD = ...
function GD:RefreshHomeCompany(home)
    local panel = home.joins
    if not home.companyRows then
        home.companyRows, home.companyView = {}, "online"
        local function tab(caption, x, view)
            local item = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
            item:SetPoint("TOPLEFT", x, -44)
            item:SetSize(92, 24)
            item:SetText(caption)
            item.GuildDBTextOnly = true
            item:SetScript("OnClick", function()
                home.companyView = view
                panel.scroll:SetVerticalScroll(0)
                if panel.scroll.GuildDBRefreshing then panel.scroll.GuildDBRefreshPosition = 0 end
                GD:RefreshUI()
            end)
            return item
        end
        home.onlineTab = tab("Online now", 14, "online")
        home.recentTab = tab("New faces", 114, "recent")
        panel.rule:ClearAllPoints()
        panel.rule:SetPoint("TOPLEFT", 14, -76)
        panel.rule:SetPoint("TOPRIGHT", -14, -76)
        panel.scroll:ClearAllPoints()
        panel.scroll:SetPoint("TOPLEFT", 14, -88)
        panel.scroll:SetPoint("BOTTOMRIGHT", -30, 14)
        home.companyEmpty = panel.content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        home.companyEmpty:SetPoint("TOPLEFT", 2, -4)
        home.companyEmpty:SetPoint("TOPRIGHT", -2, -4)
        home.companyEmpty:SetJustifyH("LEFT")
    end
    local online = {}
    for _, member in ipairs(self.bucket and self.roster or {}) do if member.online then online[#online + 1] = member end end
    table.sort(online, function(a, b) return a.name:lower() < b.name:lower() end)
    local showOnline = home.companyView ~= "recent"
    local colors = self:GetAppearanceColors()
    panel.title:SetText(showOnline and ("Guild company / " .. #online .. " online") or "New faces")
    self:StyleButton(home.onlineTab, showOnline and "primary" or nil)
    self:StyleButton(home.recentTab, not showOnline and "primary" or nil)
    home.joinText:SetShown(not showOnline)
    for index, member in ipairs(online) do
        local row = home.companyRows[index]
        if not row then
            row = CreateFrame("Button", nil, panel.content)
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            row.name:SetPoint("TOPLEFT", 4, -6)
            row.name:SetPoint("TOPRIGHT", -4, -6)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            row.status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.status:SetPoint("TOPLEFT", 4, -23)
            row.status:SetPoint("TOPRIGHT", -4, -23)
            row.status:SetJustifyH("LEFT")
            row.status:SetWordWrap(false)
            row:SetHighlightTexture("Interface/Buttons/WHITE8X8")
            row:SetScript("OnClick", function(self, mouse)
                if mouse == "RightButton" then
                    if ChatFrame_SendTell then ChatFrame_SendTell(self.member.name) end
                elseif GD:GetSetting("feature:Roster") ~= false then
                    GD.selectedRosterName, GD.activeTab = self.member.name, "Roster"
                    GD:RefreshUI()
                end
            end)
            home.companyRows[index] = row
        end
        row.member = member
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(index - 1) * 46)
        row:SetPoint("RIGHT", panel.content, "RIGHT", 0, 0)
        row:SetHeight(44)
        row.name:SetText(self:Display(member.name))
        row.name:SetTextColor(self:GetClassTint(member.classFile))
        row.status:SetText((member.level and (self:LevelText("Lv " .. member.level) .. " / ") or "") .. self:Display(member.zone or "Unknown location"))
        row.status:SetTextColor(unpack(colors.muted))
        row:GetHighlightTexture():SetVertexColor(colors.accent[1], colors.accent[2], colors.accent[3], 0.10)
        row:SetShown(showOnline)
    end
    for index = #online + 1, #home.companyRows do home.companyRows[index]:Hide() end
    home.companyEmpty:SetText(self.bucket and "No guildmates are online right now." or "Join a guild to see who is around.")
    self:StyleEmptyState(home.companyEmpty)
    home.companyEmpty:SetShown(showOnline and #online == 0)
    if showOnline then panel.content:SetHeight(math.max(80, #online * 46)) end
end
