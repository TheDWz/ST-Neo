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
