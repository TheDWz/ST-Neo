# Small-text fidelity (measured in the original's 800x600 shots)

The original draws its small text in a bitmap font with letters about 1 px further apart than ours,
and its bold text with a second copy 1 px to the right. ST-Neo's bitmap font (`comixheavy_1`) scales by
`size`; a field's `size` is therefore chosen so that its **words per line** match the original, with
`"spacing": 1` (a `FontVariation` glyph spacing, whole pixels only) where the original's letters sit apart.

| Field | size | spacing | Line pitch | Wrap width | Notes |
|---|---|---|---|---|---|
| Newspaper articles | 9 | 1 | 14 | 206 / 186 / 209 (left / middle / right column) | thin, not bold |
| Newspaper headlines | 11 | 1 | | | bold |
| Newspaper event buttons | 12 | 1 | | | bold |
| Student Thoughts rows | 9 | 1 | 14 | 148 | thin; the original clips at x 598 |
| Objectives text | 12 | 1 | 11 | 268 | bold |
| Build card description | 9 | 1 | 11 | 133 | thin |
| Tutorial text | 13 | | 13 | 208 | Arial-like in the original, no spacing; page 5's last word fits |
| Stats panels: building / student name, building values, student status | 11 | 1 | | | bold |
| Stats panels: staff / decoration name and value | 13 | 1 | | | bold |

How the numbers were found: the ink widths of whole lines and of word starts in the shots were fitted
against our font's advances (size, spacing); then, per field, the wrap width was chosen from the window of
widths where every reference line breaks at the original's word (`tests/test_small_text_wrap.gd`). The
windows are narrow (objectives: 268-269 px), so change a size or spacing and re-check them.

A one-line field centred in a box shorter than 23 px grows to 23 (a Label's minimum height), so those
fields are 23 px tall and `y` is chosen to put our baseline on the original's.

The second story of the newspaper's side columns starts at capital-top y 184 (left) and 254 (right); its
article's first line sits 22 px lower.

HUD bottom bar (ticker, Day, Students): the layout's boxes are 20 px tall and grow to a Label's 23 px, which sat the
text below the original's baseline; the ink also started 1 px right. The layout's sizes (18 ticker, 16 Day and
Students) also drew the letters 2 px taller and closer together than the original's. `ScreenFixups.fix_text` uses
size 16 / 14 / 14 with 1 px spacing (ink width and height within 2 px of the original's: "You're a millionaire!!"
147 px, "Day 116" 50 px, "9 Students" 67 vs 65 px), moves the boxes 1 px left and 3 / 2 / 2 px up and makes them
23 px, so baselines and left edges match the shots. The Students box is 8 px wider so a 3-digit count is not clipped. The
placement is the same at every window size and UI scale (measured at 800x600, 1920x1080 and 2560x1440, Original
size and Scale up); "42 Students" (76 px) fits the art box (x 377-460) only with the 1 px shift.
