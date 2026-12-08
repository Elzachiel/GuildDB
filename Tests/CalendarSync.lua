-- Run from the addon root: lua Tests/CalendarSync.lua
local now = 1798761000 -- Near the end of a UTC year.
local offset, localOffset = -8 * 3600, 0
local function calendarDate(stamp)
    local d = os.date("!*t", stamp)
    return {year=d.year, month=d.month, monthDay=d.day, hour=d.hour, minute=d.min}
end
date = os.date
time = function(fields)
    if not fields then return now end
    -- Both clocks must be interpreted with the same local timezone/DST flag.
    assert(fields.isdst == false)
    return os.time(fields) - localOffset
end
GetServerTime = function() return now end
C_DateAndTime = {
    GetCurrentCalendarTime = function() return calendarDate(now + offset) end,
    GetCalendarTimeFromEpoch = function(epoch) return calendarDate(epoch / 1000000) end,
}
local noop = function() end
local GD = {bucket={events={}}, RegisterBucket=noop, RegisterRecordHandler=noop,
    RegisterHistoryProvider=noop, RegisterCommand=noop, RegisterTab=noop,
    SendRecord=noop, PlayerName=function() return "Tester" end}
assert(loadfile("Features/Events.lua"))("GuildDB", GD)
local native, action, exported, updated, opened, selected
local function setDate(month, day, year)
    exported = {month=month, monthDay=day, year=year}
end
C_Calendar = {
    CreateGuildSignUpEvent=noop, EventSetTitle=noop, AddEvent=noop,
    EventSetDate=setDate,
    EventSetTime=function(hour, minute) exported.hour, exported.minute = hour, minute end,
    GetNumGuildEvents=function() return #native end,
    GetGuildEventInfo=function(i) return native[i] end,
    GetEventIndexInfo=function(id) return {offsetMonths=1, monthDay=2, eventIndex=id} end,
    OpenEvent=function() opened = true; return true end,
    EventCanEdit=function() return true end,
    UpdateEvent=function() updated = true end,
    ContextMenuSelectEvent=function(_, _, i) selected = i end,
    ContextMenuEventSignUp=function() action = "going" end,
    ContextMenuInviteTentative=function() action = "tentative" end,
    ContextMenuInviteDecline=function() action = "absent" end,
}
local event = {id="test", title="Timezone raid", by="Tester", at=now+86400, rsvps={}}
GD.bucket.events = {event}
local function checkTime(actual, expected)
    for _, field in ipairs({"year", "month", "monthDay", "hour", "minute"}) do
        assert(actual[field] == expected[field], "Wrong " .. field)
    end
end
for _, realmOffset in ipairs({-8*3600, 0, 19800, 14*3600}) do
    offset = realmOffset
    for _, computerOffset in ipairs({-5*3600, 0, 10*3600}) do
        localOffset = computerOffset
        GDB = {}
        assert(GD:AddEventToGameCalendar(event.id))
        checkTime(exported, calendarDate(event.at + offset))
    end
end
native = {calendarDate(event.at + offset)}
native[1].calendarType, native[1].title, native[1].eventID = "GUILD_EVENT", event.title, 42
for _, status in ipairs({"going", "tentative", "absent"}) do
    opened, selected, action = false, nil, nil
    local ok, message = GD:SetRSVPForEvent(event.id, status)
    assert(ok and message:find("signup was updated", 1, true))
    assert(action == status and selected == 42 and not opened)
end
-- Old exports can be repaired by editing, without creating another event.
native[1] = calendarDate(event.at)
native[1].calendarType, native[1].title, native[1].eventID = "GUILD_EVENT", event.title, 42
assert(GD:UpdateGameCalendarEvent(event, event.at, event.title, "", {}))
assert(updated)
checkTime(exported, calendarDate(event.at + offset))
-- Never change an ambiguous match, and keep the addon RSVP when sync fails.
native[2] = native[1]
action = nil
local ok, message = GD:SetRSVPForEvent(event.id, "going")
assert(ok and message:find("ambiguous", 1, true) and not action)
assert(event.rsvps.Tester.status == "going")
native = {}
ok, message = GD:SetRSVPForEvent(event.id, "tentative")
assert(ok and message:find("No matching", 1, true))
native = {calendarDate(event.at + offset)}
native[1].calendarType, native[1].title, native[1].eventID = "GUILD_EVENT", event.title, 42
C_Calendar.ContextMenuEventSignUp = function() error("locked") end
ok, message = GD:SetRSVPForEvent(event.id, "going")
assert(ok and message:find("locked", 1, true))
C_Calendar.ContextMenuEventSignUp = function() return false end
ok, message = GD:SetRSVPForEvent(event.id, "going")
assert(ok and message:find("rejected", 1, true))
C_DateAndTime.GetCurrentCalendarTime = nil
GDB.calendarExports = {}
ok, message = GD:AddEventToGameCalendar(event.id)
assert(not ok and message:find("conversion", 1, true))
print("Calendar sync regression checks passed")
