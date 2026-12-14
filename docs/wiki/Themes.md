# Themes

A mod can add a theme for the modern interface: one file per theme, `themes/<id>.json` in the mod's folder. The file
name is the theme's id: lower-case letters, digits and `_`, not starting with a digit, and not a built-in theme's id.
The example is `mods/examples/example-theme` (Sunset, a warm Glass).

```json
{
	"name": "Sunset",
	"base": "glass",
	"tokens": {
		"text": "#fff8f0",
		"panel_fill": "#3a1846a8",
		"accents": ["#ff9a4d", "#ff6f91", "#ffd166"]
	}
}
```

- `name` is shown in the theme lists (Settings → ST-Neo in the modern interface, the ST-Neo settings page's
  Interface row in the original).
- `base` is the built-in theme to start from: `glass` (default), `aero`, `chunky` or `notebook`. List only the
  tokens you change.
- Tokens are those of the base theme: see the tables in
  [`game/ui/modern/modern_theme.gd`](https://github.com/TheDWz/ST-Neo/blob/main/game/ui/modern/modern_theme.gd).
  A token the base doesn't have is refused, so pick the base whose look (glassy, gel, flat, paper) you want.

## Values

| Kind | Write it as |
|---|---|
| Colour | `"#rrggbb"`, `"#rrggbbaa"`, or `[r, g, b]` / `[r, g, b, a]` from 0 to 1 |
| Colour list (`accents`, `sheen`) | As many colours as the base has |
| Offset (`shadow_off`, `hi1_off`) | `[x, y]` |
| Number | A number |
| Look flag (`glass`, `gel`) | `false` turns it off |
| Font (`body_font`, `heading_font`) | A built-in font (`Inter.ttf`, `NotoSans.ttf`, `Fredoka.ttf`, `Nunito.ttf`, `Kalam-Bold.ttf`) or a `.ttf` / `.otf` file in your mod's folder |

A theme file with a mistake is skipped and the reason printed in the game's log; the rest of the mod still loads.
If the player's chosen theme comes from a mod that is turned off, the game falls back to the original interface.

Keep text readable: test your colours on the HUD, a window and the hire list, on a light and a dark part of the map.
