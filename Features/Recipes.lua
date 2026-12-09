-- Forever-only learned recipe snapshots. Never infer recipes from profession rank.
local _, GD = ...
GD:RegisterBucket("recipes", function() return {} end)
GD.RecipeProfessions = { [129]="First Aid", [164]="Blacksmithing", [165]="Leatherworking", [171]="Alchemy", [182]="Herbalism", [185]="Cooking", [186]="Mining", [197]="Tailoring", [202]="Engineering", [333]="Enchanting", [356]="Fishing", [393]="Skinning" }
local function key(name) return tostring(name or ""):lower() end
local function apply(id, stamp, author, payload)
    local owner, line = id:match("^(.*):(%d+)$")
    line = tonumber(line)
    if not GD.bucket or key(owner) ~= key(author) or not GD.RecipeProfessions[line]
        or stamp > time()+60 or stamp < time()-30*86400 or #payload > 8000 then return false end
    local ids, seen = {}, {}
    if payload ~= "" then
        if not payload:match("^%d[%d,]*%d$") and not payload:match("^%d+$") then return false end
        for value in payload:gmatch("[^,]+") do
            local spell = tonumber(value)
            if not spell or spell < 1 or spell > 2147483647 or seen[spell] then return false end
            local catalog = GD.ForeverRecipes[spell]
            if catalog and catalog[1] ~= line then return false end
            seen[spell], ids[#ids+1] = true, spell
            if #ids > 1000 then return false end
        end
        if table.concat(ids, ",") ~= payload then return false end
    end
    local member = key(author)
    if GD.ValidateRecipeReply and not GD:ValidateRecipeReply(id, stamp, payload, #ids) then return false end
    local lists = GD.bucket.recipes[member] or {}
    if lists[line] and lists[line].ts >= stamp then return false end
    lists[line] = { ids=ids, ts=stamp, by=author, payload=payload }
    GD.bucket.recipes[member] = lists
    if GD.RecipeListAccepted then GD:RecipeListAccepted(id, stamp, payload) end
    GD:QueueUIRefresh()
    return true
end
GD:RegisterRecordHandler("RC", apply, 8000)
GD:RegisterHistoryProvider(function()
    for _, lists in pairs(GD.bucket and GD.bucket.recipes or {}) do
        for line, record in pairs(lists) do
            if record.ts >= time()-30*86400 then GD:SendRecipeSummary(line, record) end
        end
    end
end)
function GD:ScanRecipes()
    if not self.bucket or not IsPlayerSpell then return end
    local own, lines = self:PresenceName(), {}
    for line in pairs(self.RecipeProfessions) do lines[line] = {} end
    for spell, entry in pairs(self.ForeverRecipes) do
        if type(entry) == "table" and lines[entry[1]] and IsPlayerSpell(spell) then lines[entry[1]][spell] = true end
    end
    -- Preserve learned custom recipes discovered in the player's own window.
    local T = C_TradeSkillUI
    if T and T.GetBaseProfessionInfo and T.GetAllRecipeIDs and T.GetRecipeInfo
        and not (T.IsDataSourceChanging and T.IsDataSourceChanging())
        and not (T.IsTradeSkillLinked and T.IsTradeSkillLinked())
        and not (T.IsTradeSkillGuild and T.IsTradeSkillGuild())
        and not (T.IsTradeSkillGuildMember and T.IsTradeSkillGuildMember()) then
        local info = T.GetBaseProfessionInfo()
        local line = info and info.professionID
        if lines[line] then
            for _, spell in ipairs(T.GetAllRecipeIDs() or {}) do
                local recipe = T.GetRecipeInfo(spell)
                if recipe and recipe.learned then lines[line][spell] = true end
            end
        end
    end
    local old = self.bucket.recipes[key(own)] or {}
    for line, learned in pairs(lines) do
        for _, spell in ipairs(old[line] and old[line].ids or {}) do
            if not self.ForeverRecipes[spell] and IsPlayerSpell(spell) then learned[spell] = true end
        end
        local ids = {}
        for spell in pairs(learned) do ids[#ids+1] = spell end
        table.sort(ids)
        local payload = table.concat(ids, ",")
        local previous = old[line]
        if #ids <= 1000 and #payload <= 8000 and (not previous or previous.payload ~= payload or previous.ts < time()-86400) then
            local stamp = math.max(time(), previous and previous.ts+1 or 0)
            local id = own..":"..line
            if apply(id, stamp, own, payload) then self:SendRecipeSummary(line, self.bucket.recipes[key(own)][line]) end
        end
    end
end
local watcher, pending = CreateFrame("Frame"), false
local function schedule()
    if pending then return end
    pending = true
    local function run() pending = false; GD:ReadNativeProfessions(); GD:ScanRecipes() end
    if C_Timer and C_Timer.After then C_Timer.After(3, run) else run() end
end
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED", "SPELLS_CHANGED", "NEW_RECIPE_LEARNED", "TRADE_SKILL_LIST_UPDATE", "GUILD_ROSTER_UPDATE"}) do pcall(watcher.RegisterEvent, watcher, event) end
watcher:SetScript("OnEvent", schedule)
GD:RegisterEventHandler("GUILDDB_GUILD_READY", schedule)

-- Native profession fallback: profession IDs, never invented recipes or ranks.
function GD:ReadNativeProfessions()
    self.nativeProfessions = nil
    local C = C_Club
    if not (self.bucket and C and C.GetGuildClubId and C.GetClubMembers and C.GetMemberInfo) then return end
    local result = {}
    local ok = pcall(function()
        local club = C.GetGuildClubId()
        if not club then return end
        for _, id in ipairs(C.GetClubMembers(club) or {}) do
            local member = C.GetMemberInfo(club, id)
            if member and type(member.name)=="string" then
                local lines, seen = {}, {}
                for _, field in ipairs({"profession1ID", "profession2ID"}) do
                    local line = member[field]
                    if self.RecipeProfessions[line] and not seen[line] then
                        seen[line], lines[#lines+1] = true, line
                    end
                end
                result[key(member.name)] = lines
            end
        end
    end)
    if ok then self.nativeProfessions = result; self:QueueUIRefresh() end
end

function GD:GetWorkshopRecipes(query, profession, member, onlineOnly)
    local result = {}
    query = tostring(query or ""):lower()
    for _, player in ipairs(self.roster or {}) do
        if (not member or key(member)==key(player.name)) and (not onlineOnly or player.online) then
            for line, record in pairs(self.bucket and self.bucket.recipes[key(player.name)] or {}) do
                if record.ts >= time()-30*86400 and (not profession or profession=="All" or self.RecipeProfessions[line]==profession) then
                    for _, spell in ipairs(record.ids) do
                        local catalog = self.ForeverRecipes[spell]
                        local item = catalog and catalog[2] > 0 and catalog[2] or nil
                        local name, icon, quality
                        if item then name, icon, quality = self:GetSheetItemInfo(item) end
                        if not name and C_Spell and C_Spell.GetSpellInfo then
                            local info = C_Spell.GetSpellInfo(spell)
                            if info then name, icon = info.name, icon or info.iconID end
                        end
                        if not name and GetSpellInfo then name, _, icon = GetSpellInfo(spell) end
                        name = name or "Recipe #"..spell
                        local professionName = self.RecipeProfessions[line]
                        if query=="" or (name.." "..player.name.." "..professionName):lower():find(query,1,true) then
                            result[#result+1] = {name=name, icon=icon, quality=quality, item=item, spell=spell, player=player, profession=professionName, ts=record.ts}
                        end
                    end
                end
            end
        end
    end
    table.sort(result, function(a,b) if a.name~=b.name then return a.name<b.name end; return a.player.name<b.player.name end)
    return result
end

-- Catalog coverage: missing means unconfirmed, not uncraftable.
function GD:GetWorkshopCatalog(query, profession, member, onlineOnly, mode)
    if member then return self:GetWorkshopRecipes(query, profession, member, onlineOnly) end
    local known = self:GetWorkshopRecipes("", profession, nil, false)
    local grouped = {}
    for _, entry in ipairs(known) do
        local row = grouped[entry.spell]
        if not row then row=entry; row.crafters={}; grouped[entry.spell]=row end
        row.crafters[#row.crafters+1] = entry.player
        if entry.player.online and not row.player.online then row.player=entry.player end
    end
    local candidates = {}
    if mode == "guild" then
        for _, entry in pairs(grouped) do candidates[#candidates+1]=entry end
    else
        for spell, catalog in pairs(self.ForeverRecipes) do
            local professionName = self.RecipeProfessions[catalog[1]]
            if professionName and (not profession or profession=="All" or profession==professionName) then
                local entry = grouped[spell]
                if not entry then
                    local name, icon, quality
                    local item = catalog[2]>0 and catalog[2] or nil
                    if C_Spell and C_Spell.GetSpellInfo then
                        local info = C_Spell.GetSpellInfo(spell)
                        if info then name, icon=info.name,info.iconID end
                    elseif GetSpellInfo then name, _, icon=GetSpellInfo(spell) end
                    if item and GetItemInfo then
                        local itemName, _, itemQuality, _, _, _, _, _, _, itemIcon=GetItemInfo(item)
                        name, icon, quality=itemName or name,itemIcon or icon,itemQuality
                    end
                    entry={name=name or "Recipe #"..spell,icon=icon,quality=quality,item=item,spell=spell,
                        profession=professionName,crafters={},unconfirmed=true,player={name="No confirmed crafter",online=false}}
                end
                if mode~="gaps" or entry.unconfirmed then candidates[#candidates+1]=entry end
            end
        end
        -- Learned custom recipes can be newer than the bundled catalog.
        if mode~="gaps" then
            for spell, entry in pairs(grouped) do
                if not self.ForeverRecipes[spell] then candidates[#candidates+1]=entry end
            end
        end
    end
    query=tostring(query or ""):lower()
    local result={}
    for _, entry in ipairs(candidates) do
        local names={entry.name,entry.profession}
        for _, player in ipairs(entry.crafters or {}) do names[#names+1]=player.name end
        if (not onlineOnly or entry.player.online) and (query=="" or table.concat(names," "):lower():find(query,1,true)) then
            result[#result+1]=entry
        end
    end
    table.sort(result,function(a,b) if a.name~=b.name then return a.name<b.name end; return a.spell<b.spell end)
    return result
end
