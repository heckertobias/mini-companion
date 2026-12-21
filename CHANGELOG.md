# Changelog

## [1.0.2] - 2026-09-20
- fixed the Rematch right-click entry "Keep Out Permanently" disappearing: the menu entry is now re-checked right before Rematch opens the pet menu instead of only once at login (Rematch registers its menus in a PLAYER_LOGIN handler that can be skipped when another handler errors)
- fixed a lua error when opening the Blizzard Pet Journal (`ScrollBoxListMixin.Event.OnUpdate` no longer exists), which also broke the Alt+click selection and the marker icon
- `/mc status` now also reports whether the Rematch menu entry is hooked

## [1.0.1] - 2026-08-14
- updated for World of Warcraft 12.1.0

## [1.0.0] - 2026-06-30
- initial release
- keeps your chosen companion pet summoned: re-summons it when you start moving if it isn't already out
- does not re-summon while in combat, dead/ghost, or mounted
- per-character pet selection (saved per character)
- Rematch integration: right-click a pet > "Keep Out Permanently" to choose your pet, with a marker icon on the pet in the list
- without Rematch: Alt+click a pet in the Blizzard Pet Journal, marked with a small overlay icon
- `/mc status` and `/mc clear` slash commands
