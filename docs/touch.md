# Touch input

Works on Android and on Windows/Linux touchscreens; mouse, keyboard and gamepad are unchanged. Godot turns the first
finger into the left mouse button (`input_devices/pointing/emulate_mouse_from_touch`), so every button of both UIs
already works. `game/util/touch_input.gd` (autoload `TouchInput`, like `PadCursor`) adds the rest.

- `TouchInput.active` is true while the last input was touch (a finger, or the emulated mouse Godot makes from one);
  a real mouse event elsewhere clears it. No edge pan and the building bar show only while it is set.
- A tap acts on lift, not on touch-down: in the world view the emulated left press waits, and only a finger that did
  not travel more than 10 px, did not long-press and had no second finger runs it (`TouchInput.is_tap()`). While
  placing, a tap moves the ghost (`set_ghost_ground_point`) and never places.
- One finger dragging on the view pans the camera (not while painting a path or fence: then it paints). Two fingers:
  pinch zooms continuously, the midpoint pans, a twist past 30 degrees rotates 90 degrees once per gesture
  (clockwise = `rotate_left`). A second finger ends a paint stroke.
- Long press (0.5 s, under 1.5 mm of travel) sends a right click, so rotating the ghost, cancelling a hire, ending a
  paint and cancelling a staff drop work as with the mouse. On the original HUD it also shows the button's tooltip
  (`_touch_tip`), and lifting that finger does not press the button (`UiWidget` presses only on a tap); taps and
  touch hovers never show it.
- Modern UI: the paint bar's Done button (shown while painting) and the ticker's pin (shown while the message points at
  a building; it centres the camera there, as F does) are ordinary taps on the HUD. Painting with one finger and
  panning with two work as above.
- While placing and touching, `TouchBuildBar` (`game/ui/touch_build_bar.gd`) shows Rotate, Place, Cancel and a "Keep
  placing" toggle (shift-click). It takes the modern theme's panel and buttons, or plain flat ones under the original.
- The original HUD's pause banner says "tap to continue" (ST-Neo's own line, not the import's) while touch is in use
  (the last input was touch, or this is Android); a tap on the world or the banner resumes the game, unless a
  placement, paint, hire or staff drop is using the tap. Under a mouse it keeps the original's "press SPACEBAR".
- A UI scale setting changed in a running game (Original size, Sharp whole-number scaling) relays out every
  `UiScreen` at once (`UiScreen.relayout_all`, called by `UserSettings.apply_display`). Before, a build menu's
  slide-out row (placed on opening) took the new scale while the rest of the HUD kept the old one: blank slots,
  stray locks and a loose bar on a phone (THE-159). The original UI is still small on a phone with those on; the
  settings say so on Android.
- Every scrolling area of the modern UI is a `TouchScroll` (`game/ui/modern/touch_scroll.gd`), not a plain
  `ScrollContainer`: a finger that lands inside it and travels past the tap slop scrolls it, buttons included (Godot only
  scrolls from controls that let touch pass, and a Button does not), and the press of the button under the finger is
  cancelled so lifting does not click it. A tap and the mouse work as before. Use it for any new scroll area.
- Refusals (placing, painting) show player text from `BuildSession.refusal_text`, not the check's ids.
- ST-Neo's settings page: a row's label presses its radio too, the "< Original settings" / "ST-Neo settings..." button
  sits bottom-right (clear of the page's text), and on Android the Window block is left out.
- Interior view and the asset viewer's orbit camera: pinch zooms; the orbit camera's one finger orbits (its emulated
  left drag) and two fingers pan. Gestures only count when the first finger landed on that view, not on a HUD control.

Trying it on a desktop: in a local project override (do not commit) set `input_devices/pointing/emulate_touch_from_mouse`
to true; the mouse then makes one finger.
