-- Run from the addon root: lua Tests/CharacterSheet.lua
local now, sent = 1800000000, 0
time = function() return now end
GetTime = function() return now end
CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end } end
GetInventoryItemLink = function(_, slot) return slot == 1 and "|Hitem:12345:0:0:0|h[Test helm]|h" or nil end
GetItemCount = function(id) return id == 16309 and 1 or 0 end
UnitFactionGroup = function() return "Horde" end
IsQuestFlaggedCompleted = function(id) return id == 6602 end
local GD = { bucket = {}, handlers = {}, roster = { {name="Bob", online=true} } }
function GD:RegisterBucket(name, default) self.bucket[name] = default() end
function GD:RegisterRecordHandler(kind, handler) self.handlers[kind] = handler end
function GD:RegisterHistoryProvider() end
function GD:RegisterEventHandler() end
function GD:QueueUIRefresh() end
function GD:SendRecord() sent = sent + 1 end
function GD:PresenceName() return "Alice" end
function GD:GetProfile(name) if name == "Alice" then return { alts = "Bob; Alice, Non Member, bob" } end end
assert(loadfile("Features/CharacterSheet.lua"))("GuildDB", GD)
assert(GD:PublishCharacterSheet(true))
local own = GD:GetCharacterSheet("Alice")
assert(own.gear[1] == "item:12345:0:0:0" and own.gear[2] == "-")
assert(own.keys == "100000" and own.attunements == "quuu")
assert(not GD:PublishCharacterSheet() and sent == 1, "Do not rebroadcast unchanged equipment")
assert(GD:SetCharacterAttunements({["Molten Core"]=true}))
assert(GD:GetCharacterSheet("Alice").attunements == "qmuu")
assert(not GD.handlers.CS("Alice", now + 999, "Alice", own.payload))
assert(not GD.handlers.CS("Bob", now, "Alice", own.payload))
assert(not GD.handlers.CS("Bob", now, "Bob", "1\ninvalid"))
assert(not GD.handlers.CS("Bob", now, "Bob", own.payload:gsub("12345", "bad")))
assert(GD.handlers.CS("Bob", now, "Bob", own.payload:gsub("12345", "98765")))
assert(GD:GetCharacterSheet("Bob").gear[1] == "item:98765:0:0:0")
assert(GD:GetCharacterSheet("Alice").gear[1] == "item:12345:0:0:0", "A peer's equipment must not replace ours")
assert(not GD.handlers.CS("Bob", now - 1, "Bob", own.payload))
local alts = GD:GetCharacterAlts("Alice")
assert(#alts == 2 and alts[1].member.name == "Bob" and alts[2].member == nil)
IsQuestFlaggedCompleted = function() return false end
GetItemCount = function() return 0 end
now = now + 2
assert(GD:SetCharacterAttunements({Onyxia="not"}))
assert(GD:GetCharacterSheet("Alice").attunements == "nuuu", "Explicitly not attuned must remain distinct from unknown")
GetInventoryItemLink, GetItemCount, IsQuestFlaggedCompleted = nil, nil, nil
now = now + 5
assert(GD:SetCharacterAttunements({}))
assert(GD:GetCharacterSheet("Alice").keys == "uuuuuu")
assert(GD:GetCharacterSheet("Alice").attunements == "uuuu")
assert(GD:GetCharacterSheet("Alice").gear[1] == "?")
local before=sent
assert(GD:RequestMemberSheet("Bob"))
assert(not GD:RequestMemberSheet("Bob"),"Rate-limit repeated profile requests")
assert(sent==before+1)
assert(not GD.handlers.CQ("Bob",now,"Alice",""),"Only the requested character replies")
assert(GD.handlers.CQ("Alice",now,"Bob",""),"Opening a remote profile can request a fresh self-published snapshot")
assert(not GD.handlers.CQ("Alice",now,"Bob",""),"Rate-limit snapshot replies")
GD.bucket = nil
assert(not GD:PublishCharacterSheet(true))
print("Character snapshots passed: gear, key evidence, detected/manual/unknown attunements, per-member isolation, validation, expiry ordering, alt matching, and missing APIs.")
