# 0.3.0 — Major change: in-game calendar synchronization

- Convert addon event timestamps to realm time when creating, editing, and matching in-game calendar entries, including date rollover across timezones.
- Submit Going, Maybe, and Absent signups directly to the matching native calendar entry without depending on asynchronous event opening.
- Keep older, incorrectly timed exports reachable for correction through event editing.
- Preserve addon signups when native calendar sync fails and report the actual failure reason.
- Add calendar synchronization regression checks covering timezone offsets, date rollover, signup actions, ambiguous matches, and API failures.

GuildDB update: guild activity tracking and interface refinements.
