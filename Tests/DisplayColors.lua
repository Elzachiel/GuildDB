-- Run from the addon root: lua Tests/DisplayColors.lua
unpack=unpack or table.unpack
local GD={roster={{name="Alice",classFile="MAGE"}}}
function GD:Display(text) return tostring(text or "") end
assert(loadfile("Core/DisplayColors.lua"))("GuildDB",GD)
assert(GD:LevelText("Level 60"):find("|cffffd438Level 60|r",1,true))
assert(GD:DKPText(-100):find("|cffff9433-100|r",1,true))
local r,g,b=GD:GetRarityTint(4);assert(r==.64 and g==.21 and b==.93)
r,g,b=GD:GetRarityTint(1);assert(r==1 and g==1 and b==1)
r,g,b=GD:GetRarityTint(nil);assert(r==.62 and g==.62 and b==.62)
assert(GD:ClassText("Alice"):find("|cff40c7ebAlice|r",1,true))
CUSTOM_CLASS_COLORS={MAGE={r=.1,g=.2,b=.3}}
r,g,b=GD:GetClassTint("mage");assert(r==.1 and g==.2 and b==.3)
ITEM_QUALITY_COLORS={[4]={r=.7,g=.2,b=.9}}
r,g,b=GD:GetRarityTint(4);assert(r==.7 and g==.2 and b==.9)
print("Semantic colors passed: class/custom colors, item quality/fallbacks, yellow levels, and orange signed DKP values.")
