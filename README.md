# ST-Neo

A free, open-source, native remake of the engine for **School Tycoon** (2004, Cat Daddy Games),
built with Godot 4. 64-bit, for Windows, Linux and macOS, with no Wine or Proton.

**Bring your own copy.** ST-Neo contains no game data. It loads the models, textures, sounds,
music and rules from a School Tycoon disc (or a rip of one) that you own. We do not condone piracy,
and this repository will never host or link to game files.

ST-Neo is an unofficial fan project. It isn't affiliated with or endorsed by the original
developer or publisher. "School Tycoon" is used only to say which game's files ST-Neo reads.

## Status

Early research. Nothing is playable yet. See [ROADMAP.md](ROADMAP.md).

What works today:
- `tools/bin2iso.py`: turns a raw `.bin` disc rip into a mountable `.iso`
- `tools/isextract.py`: unpacks the game files from the disc's installer and MD5-verifies each one
- `tools/tex2png.py`: decodes the game's `.tex` textures to PNG

Format research lives in [docs/formats.md](docs/formats.md).

## Playing the original today

On Windows 10/11, the original game can run with a few tweaks: see [windows-kit/](windows-kit/README.md).

## Tools (Python 3, no dependencies)

```
python3 -I tools/bin2iso.py SchoolV1.bin              # -> SchoolV1.iso
7z x SchoolV1.iso -odisc                              # or mount the ISO
python3 -I tools/isextract.py disc extracted          # unpack + verify the game files
python3 -I tools/tex2png.py extracted/Data/Textures/studentshadow.tex out.png
```

## Contributing

See [AGENTS.md](AGENTS.md). The rules there apply to humans too, above all: never commit game files.

## License

[GPL-3.0-or-later](LICENSE). Anyone who distributes a modified version must publish its source
under the same license.
