# M8 — Audio

**Done when** the music changes the way it does in the original, and buildings and people make the right sounds
(ROADMAP).

## What we had
- An audio browser (M2) that decodes the disc's MS-ADPCM WAVs and lists the DirectMusic segments' embedded waves,
  and the map's ambience (birds) from M3. No music, no interface sounds, no voices, no buses or volume settings.

## Phases
**A. Studies (oracle, video).** Three studies (music; interface; world and voices) and a follow-up that answered
most open questions, written up in `docs/audio.md`: segment playback rules and what plays when (2), the day fades
with Day 1 shifted (2.4), the music slider curve (2.5), every interface sound by screen (3), voices, `.sndt`
triggers, building keys, events, ambience and the distance and zoom curves (4). Under Wine the original plays sound
effects only with the disc's own DirectX DLLs and never plays music, so music timings came from a patched Wine
`dmime` that logs the script's calls, plus reference video.

**B. Builds (board tickets, in parallel).**
- THE-138: buses Music, SFX and Ambient (`default_bus_layout.tres`); the three sliders set them live on the measured
  40·log10 curve; the Detail radio picks the stereo `_hi` files (`AudioCatalog.path_for_detail`).
- THE-139: the music director (`game/audio/music_director.gd`, autoload `Music`): menu, tutorial, load and map
  music from the import's segments (QOA copies written at import, importer 17), day fades, ducking, and the
  emergency theme for disasters, fires and food poisoning.
- THE-140: interface sounds (`game/ui/ui_sounds.gd`) for the shell, HUD, panels and building; alert lines' sounds.
- THE-141: people's `.sndt` triggers (`game/people/sound_triggers.gd`) at the measured distance and zoom levels.
- THE-142: voices and building sounds (`game/scenes/world/world_sounds.gd`): a student's select voice, a building's
  Select click, interior LoopWindow loops, a carried staff member's dangle.
- THE-148: disaster and fire sounds: the tornado's positional loop, the earthquake, the hurricane's loop, a fire loop
  per burning building; a disaster in a loaded save restarts its sound.

## Done
- Every measured rule in `docs/audio.md` sections 2-4 has a test (music director calls and their timing, the day
  fades, the slider curve, each screen's interface sounds, triggers and their gains, voices, building keys, events).
- An end-to-end recording of ST-Neo's own output (Godot's movie writer: main menu, then a challenge start) has sound
  throughout, at about -17 to -22 dBFS, with the load music between the menu and the map.

## Accepted gaps
- Nobody has listened to ST-Neo's music against the original yet; it follows the logged script calls and video.
- Guesses in code, marked `shortcut:` or "guess": positional radii for the dangle, tornado and fire; the fire's
  volume; city and farm music re-picking at random on each repeat; one wave cut at its segment's end; interface
  sounds the doc marks guess or never heard stay silent.
- Loops keep playing while the game is paused, as the LoopWindow and dangle sounds do.
- The open questions left in `docs/audio.md` section 6.
