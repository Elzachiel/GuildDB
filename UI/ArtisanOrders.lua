local _, GD = ...
local function label(parent,font)
    local value=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlightSmall")
    value:SetJustifyH("LEFT")
    return value
end
local function openRequests()
    GD.activeTab,GD.workshopView="Requests","Crafting"
    GD:RefreshUI()
end
function GD:SetupArtisanOrders(panel)
    local orders=CreateFrame("Frame",nil,panel,"BackdropTemplate")
    orders:SetPoint("TOPRIGHT",-16,-14)
    orders:SetPoint("BOTTOMRIGHT",-16,16)
    orders:SetWidth(248)
    orders:SetBackdrop({bgFile="Interface/Buttons/WHITE8X8",edgeFile="Interface/Buttons/WHITE8X8",edgeSize=1})
    orders.title=label(orders,"GameFontNormalLarge")
    orders.title:SetPoint("TOPLEFT",12,-12)
    orders.title:SetText("Craft orders")
    orders.filters={}
    for i,mode in ipairs({"Open","Mine"}) do
        local button=CreateFrame("Button",nil,orders,"UIPanelButtonTemplate")
        button:SetSize(100,26)
        button:SetPoint("TOPLEFT",12+(i-1)*110,-42)
        button:SetText(mode)
        button:SetScript("OnClick",function() orders.mode=mode; orders.scroll:SetVerticalScroll(0); GD:RefreshArtisanOrders(panel) end)
        orders.filters[i]=button
    end
    orders.scroll=CreateFrame("ScrollFrame",nil,orders)
    orders.scroll:SetPoint("TOPLEFT",10,-82)
    orders.scroll:SetPoint("BOTTOMRIGHT",-24,56)
    orders.child=CreateFrame("Frame",nil,orders.scroll)
    orders.child:SetSize(210,80)
    orders.scroll:SetScrollChild(orders.child)
    orders.rows={}
    orders.scroll:HookScript("OnVerticalScroll",function() GD:RefreshArtisanOrders(panel) end)
    orders.empty=label(orders.child)
    orders.empty:SetPoint("TOPLEFT",4,-4)
    orders.empty:SetWidth(200)
    orders.empty:SetWordWrap(true)
    orders.manage=CreateFrame("Button",nil,orders,"UIPanelButtonTemplate")
    orders.manage:SetPoint("BOTTOMLEFT",12,14)
    orders.manage:SetPoint("BOTTOMRIGHT",-12,14)
    orders.manage:SetHeight(28)
    orders.manage:SetText("Open crafting requests")
    orders.manage:SetScript("OnClick",openRequests)
    panel.orders=orders
end
function GD:RefreshArtisanOrders(panel)
    local orders=panel.orders
    if not orders or orders.refreshing then return end
    orders.refreshing=true
    local colors=self:GetAppearanceColors()
    self:StyleSurface(orders)
    orders.title:SetTextColor(unpack(colors.text))
    for i,button in ipairs(orders.filters) do self:StyleButton(button,(orders.mode or "Open")==({"Open","Mine"})[i] and "primary" or nil) end
    self:StyleButton(orders.manage)
    local enabled=self:GetSetting("feature:Requests")~=false
    orders.manage:SetEnabled(enabled and self.bucket~=nil)
    local entries={}
    local own=self.PresenceName and self:PresenceName():lower() or ""
    if enabled then
        for _,entry in ipairs(self.GetActiveCraftingRequests and self:GetActiveCraftingRequests() or {}) do
            if orders.mode~="Mine" or entry.by:lower()==own or (entry.crafter or ""):lower()==own then entries[#entries+1]=entry end
        end
    end
    local width=math.max(120,orders.scroll:GetWidth())
    if orders.child:GetWidth()~=width then orders.child:SetWidth(width) end
    local first=math.max(1,math.floor(orders.scroll:GetVerticalScroll()/72)+1)
    local used=0
    for index=first,math.min(#entries,first+math.ceil(orders.scroll:GetHeight()/72)+1) do
        used=used+1
        local entry=entries[index]
        local row=orders.rows[used]
        if not row then
            row=CreateFrame("Button",nil,orders.child)
            row.title=label(row,"GameFontNormalSmall")
            row.title:SetPoint("TOPLEFT",4,-6)
            row.title:SetPoint("TOPRIGHT",-4,-6)
            row.title:SetHeight(28)
            row.title:SetWordWrap(true)
            row.meta=label(row)
            row.meta:SetPoint("TOPLEFT",4,-40)
            row.meta:SetPoint("TOPRIGHT",-4,-40)
            row.meta:SetWordWrap(false)
            row:SetScript("OnClick",openRequests)
            orders.rows[used]=row
        end
        row:SetPoint("TOPLEFT",0,-(index-1)*72)
        row:SetWidth(width)
        row:SetHeight(66)
        row.title:SetText(self:Display(entry.item))
        row.title:SetTextColor(unpack(colors.text))
        row.meta:SetText(self:Display(entry.by).." / "..(entry.status=="claimed" and "Claimed" or "Open"))
        row.meta:SetTextColor(unpack(colors.muted))
        row:Show()
    end
    for i=used+1,#orders.rows do orders.rows[i]:Hide() end
    orders.empty:SetText(not enabled and "Crafting requests are disabled for this guild." or not self.bucket and "Join a guild to view craft orders." or "No matching craft orders. Click a guild recipe to request a craft.")
    orders.empty:SetTextColor(unpack(colors.muted))
    orders.empty:SetShown(#entries==0)
    local height=math.max(80,#entries*72,orders.scroll:GetHeight())
    if orders.child:GetHeight()~=height then orders.child:SetHeight(height) end
    self:StyleScrollFrame(orders.scroll)
    orders.refreshing=nil
end
