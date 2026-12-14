# Audio

Every sound and every piece of music comes from the player's own import (`<import>/sounds/...`). The repository ships no audio. If a file is missing, that sound stays silent and nothing crashes.

Full reference: [docs/audio.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/audio.md). That document covers the measured behaviour of the original game. This page covers how our code is organised.

## Buses and volumes

`game/default_bus_layout.tres` defines three buses, each of which sends to Master:

| Bus | Slider (`UserSettings.VOLUME_BUSES`) | Used by |
|---|---|---|
| `Music` | `music` | `MusicDirector` |
| `SFX` | `sound_effects` | `UiSounds`, `WorldSounds`, `SoundTriggers` |
| `Ambient` | `ambient` | `AmbientSound` |

- Volumes are stored in `settings.cfg` under `[volume]`, each from 0 to 1. The defaults are 1.0, 0.5 and 0.7, which are the original's.
- `UserSettings.volume_db(v)` returns `40·log10(v)` dB, so amplitude is v². A value of 0 gives -80 dB, which is silent.
- `UserSettings.apply_volume(channel, v)` sets the bus level. If the bus does not exist, it does nothing.
- The volume sliders apply the value live while you drag and save it when you release. This holds for the original options screen (`shell.gd`, `_on_volume_input`) and for the modern Sound tab (`ModernSettingsWindow._sound_page`).
- The Detail setting also picks the audio quality. `UserSettings.audio_detail()` returns the same stored value. At Medium and High, `AudioCatalog.path_for_detail()` uses the `<name>_hi` file next to the requested file, if the import has one.

## AudioCatalog (`game/viewer/audio_catalog.gd`)

AudioCatalog is the shared loader for audio files.

- `scan(import_dir)` lists every `.wav` and `.ogg` under `sounds/`. For each file it records `path`, `group`, `name` and `kind`, where `kind` is `music` for files under `sounds/music` and `sound` otherwise.
- `load_stream(entry)` loads one file:
  - OGG files load as Vorbis.
  - For WAV files it reads the format tag in the file header. MS-ADPCM files are decoded with `MsAdpcm` (`game/importer/ms_adpcm.gd`), because Godot's WAV loader cannot read them. All other WAVs use `AudioStreamWAV.load_from_file`.
- The asset viewer's audio browser (`game/scenes/viewer/audio_browser.gd`) is built on `scan` and `load_stream`.

## UiSounds (`game/ui/ui_sounds.gd`)

UiSounds plays the original's interface sounds.

- `_TABLE` maps each screen key and widget name to a pair: a hover sound and a click sound. A click entry can be an array with one sound per widget instance. An entry keyed `@<container>` covers every widget in that container.
- Widgets with no entry are silent. So are the entries that docs/audio.md marks as a guess or as never heard.
- `hover(screen_key, wname, container)` and `click(screen_key, wname, container, instance, selected)` return a sound name. `click` handles two HUD special cases: a speed radio button that is already selected plays nothing, and the pause button sounds only on the click that unpauses.
- `play(import_root, sound)` plays one sound:
  - It looks for `sounds/ui/<name>.wav`. A name containing a `/` names another folder under `sounds/` instead.
  - It plays through a single shared `AudioStreamPlayer` on `SFX` with `max_polyphony = 8`.
  - It stays silent on a headless display.
  - Tests set `UiSounds.sink` to capture the sound names instead of playing them.
- Who calls it:
  - `UiScreen` hooks every `UiWidget`. The click sound is played before `widget_pressed` is emitted, so the sound sees the widget's state from before the click.
  - The modern UI reuses the original's sounds through `ModernWindow.hook_sound(control, root, screen_key, wname, ...)`. For example, `ModernHud._RAIL_SOUNDS` maps each rail category to the original build-menu button it corresponds to. A modern control with no original counterpart is silent.

## MusicDirector (`game/audio/music_director.gd`, autoload `Music`)

The soundtrack is a set of segments. One segment plays at a time, and at most one more is queued behind it.

- **Segment table**: `MusicDirector.segments`, built by `_build_segments()`. Each segment has:
  - `length`
  - `loops`
  - a start `boundary`: `IMMEDIATE`, `MARKER_ELSE_END` or `MARKER_ELSE_BAR`
  - a bar length
  - marker times
  - `variations`, each a list of `[start s, wav]` pieces
  - `cycle`, which steps through the variations in order instead of picking at random

  The in-game city and farm loops are built from pieces placed in fixed slots.
- **Game calls**: `volume()`, `music_menu()`, `music_load()`, `music_tutorial()`, `map_music(map)` (`city`, `farm` or `beach`), `ff_music()` (the emergency theme), `volume_fade_out()` / `volume_fade_in()` (5 s and 3 s, linear in dB), `volume_duck_out()` / `volume_duck_in()`, `reset_duck_fade()` and `stop_everything()`. A `Mode` enum (MENU, CITY, FARM, BEACH, EMERGENCY) decides which transition a call makes.
- **Callers**:
  - `shell.gd` plays menu music on the first main menu, loading music while a world loads, and tutorial music.
  - `WorldView._sync_music()` fades the music in and out over the school day, and switches to `ff_music()` while a disaster, fire or outbreak is running.
- **Timing**: `advance(dt)` moves the state forward using real time. Music ignores game speed and pause (`PROCESS_MODE_ALWAYS`). Tests call `advance()` with a fake clock and need no playback. `segment_started(segment)` is emitted each time a segment starts.
- **Files**: music does not play the disc's WAVs. During import, `ImportJob` writes a QOA copy of each music WAV (`MsAdpcm.to_qoa`) to `sounds/music/<segment>.sgt/<wav>.res`, and `_stream()` loads those copies. An import made before this step existed plays no music.
- `level_db` is relative to the Music bus, so 0 dB means the slider's own level.

## World sounds

| Class | File | What it plays |
|---|---|---|
| `WorldSounds` | `game/scenes/world/world_sounds.gd` | A student's voice when selected, a carried staff member's dangle loop, a building's select click, the interior loop, and disaster and fire sounds (through `bind_events`). Timing runs in `tick()` |
| `SoundTriggers` | `game/people/sound_triggers.gd` | Per-model `.sndt` triggers that fire as an animation plays. `gain()` applies distance falloff between a min and max radius; `zoom_gain()` scales the level with map zoom |
| `AmbientSound` | `game/world/ambient_sound.gd` | Map ambience: a looping bed, or weighted random one-shots, on the `Ambient` bus |

All three classes take a seedable `rng`, or expose signals such as `played`, `fired` and `one_shot_played`, so tests can check them without hearing audio (see [[Testing and Tools|Testing-and-Tools]]). The sliders are described in [[Input and Platforms|Input-and-Platforms]].
