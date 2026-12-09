-- Semantic display colors are independent of the selected interface accent.
local _, GD = ...
GD.DisplayColors = { level = {1, .83, .22}, dkp = {1, .58, .20} }
local classes = {
    WARRIOR={.78,.61,.43}, PALADIN={.96,.55,.73}, HUNTER={.67,.83,.45},
    ROGUE={1,.96,.41}, PRIEST={1,1,1}, SHAMAN={0,.44,.87},
    MAGE={.25,.78,.92}, WARLOCK={.53,.53,.93}, DRUID={1,.49,.04},
}
local qualities = { [0]={.62,.62,.62}, [1]={1,1,1}, [2]={.12,1,0},
    [3]={0,.44,.87}, [4]={.64,.21,.93}, [5]={1,.50,0}, [6]={.90,.80,.50}, [7]={0,.80,1} }
function GD:GetClassTint(token)
    token = tostring(token or ""):upper()
    local color = CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[token] or RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    if color then return color.r, color.g, color.b end
    local fallback = classes[token]
    if fallback then return fallback[1], fallback[2], fallback[3] end
    return .84,.89,.94
end
function GD:GetRarityTint(quality)
    local color = quality ~= nil and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color then return color.r,color.g,color.b end
    local fallback = qualities[quality] or qualities[0]
    return fallback[1],fallback[2],fallback[3]
end
local function wrap(text,r,g,b)
    return ("|cff%02x%02x%02x%s|r"):format(math.floor(r*255+.5),math.floor(g*255+.5),math.floor(b*255+.5),tostring(text or ""))
end
function GD:ClassText(name, token)
    if not token then
        for _, member in ipairs(self.roster or {}) do
            if tostring(member.name):lower()==tostring(name):lower() then token=member.classFile or member.class;break end
        end
    end
    return wrap(self:Display(name),self:GetClassTint(token))
end
function GD:LevelText(value) return wrap(value,unpack(self.DisplayColors.level)) end
function GD:DKPText(value) return wrap(value,unpack(self.DisplayColors.dkp)) end
