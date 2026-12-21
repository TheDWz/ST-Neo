# Playing ST-Neo

ST-Neo is a free remake of the engine of School Tycoon (2004). It runs on Windows, Linux, macOS and Android.

ST-Neo does not contain any of the game's files. You need your own copy of School Tycoon. We do not condone piracy: use a disc you own, or a copy you made of your own disc.

## What you need

- Your own School Tycoon disc, or a copy you made of it. A copy can be:
  - a folder with the disc's files (the folder has a file called `data1.hdr`),
  - an `.iso` file,
  - a `.bin` file with its `.cue` file. Keep both in the same folder,
  - a `.zip` file holding any of these (a disc image, or the installed folder). One file is easier to copy to a phone.
- Or an installed copy of the game: the folder where it is installed (the folder has a folder called `Data`).
- A 64-bit computer.

## Download and start

Download the ST-Neo build for your system from the [Releases page](https://github.com/TheDWz/ST-Neo/releases). If
the download is a `.zip` file, unzip it first.

### Windows

1. Double-click `ST-Neo.exe`.
2. Windows may say it protected your PC. Click **More info**, then **Run anyway**. ST-Neo is not signed, so Windows asks.

### Linux

1. Open a terminal in the folder with `ST-Neo.x86_64`.
2. Make it runnable: `chmod +x ST-Neo.x86_64`
3. Start it: `./ST-Neo.x86_64`

### macOS

1. Unzip the download. You get `ST-Neo.app`.
2. The first time only: right-click (or Control-click) `ST-Neo.app` and choose **Open**. Then click **Open** again. ST-Neo is not signed, so macOS asks.

### Android (phones and tablets)

1. Copy `ST-Neo-arm64.apk` (phones and tablets) or `ST-Neo.apk` (also runs on x86_64
   devices and emulators) to the device and open it. Android asks to allow installing from that app (your browser or file
   manager): allow it, then tap **Install**. ST-Neo is not in an app store.
2. Copy your disc image to the device's **Download** folder: an `.iso`, a `.bin` with its `.cue`, or one `.zip` with
   either inside (the easiest: one file). A USB cable or any file-sharing app works.
3. Start ST-Neo. The first time you choose a file, ST-Neo asks for **All files access** and opens Android's settings
   page for it: turn it on and go back. ST-Neo needs it only to read your disc image.

## First run: import your game

The first screen asks for your game files.

1. Click **Choose folder...** (for your disc drive, a disc folder or an installed copy), or **Choose disc image...** (for an `.iso`, `.bin`, `.cue` or `.zip`).
2. Click **Import**.
3. Wait. The import takes under a minute on a modern computer and a few minutes on a phone. Keep ST-Neo open: the screen
   stays on during the import. If the import is interrupted, ST-Neo imports again on the next start. A bar shows the progress. **Cancel** stops it.
4. When the import finishes with no errors, the main menu opens. After that, ST-Neo opens straight to the menu while the import is current.

ST-Neo reads the files it made from your game. You need the disc again only to import it again.

### Where ST-Neo keeps its files

ST-Neo keeps everything in Godot's user folder for the app named ST-Neo:

| System | Folder |
|---|---|
| Windows | `%APPDATA%\Godot\app_userdata\ST-Neo` |
| Linux | `~/.local/share/godot/app_userdata/ST-Neo` |
| macOS | `~/Library/Application Support/Godot/app_userdata/ST-Neo` |

Inside it:

- `import/`: the files ST-Neo made from your game, and `report.json`, the import's report.
- `saves/`: your saved schools (`.stsave` files).
- `settings.cfg`: your settings.
- `progress.cfg`: your best times in challenges.

### Import again

Use this to import a new disc or copy. Click **ST-Neo** on the main menu, then **Re-import the game files**. Choose your files and click **Import again**. Your current import stays in place until the new one starts.

## Settings

The main menu has two settings pages. **Settings** opens the original's options page. **ST-Neo** (the title where the
original had Run Updater) opens ST-Neo's own settings.

Original options page:

- **Detail** (Low, Medium, High): how sharp the sun's shadows are. Medium and High also play the stereo versions
  of the sounds.
- **Color Depth**: greyed out. Every display shows full colour.
- **Screen Size** (800x600, 1024x768, 1280x960): the size of the window.
- **Shadow Detail**: Shadow Maps or Vertex Lighting.
- **Sound Effects**, **Music** and **Ambient** sliders: the volume of each, changed as you drag.

ST-Neo settings page:

- **UI size**: **Scale up to fit the window** (the original's screens grow to fit), or **Original size, never enlarged** (the screens keep their size, and more of the school shows around them). **Sharp whole-number scaling** keeps the edges sharp when scaling up.
- **Window**: Windowed, Fullscreen or Borderless window.
- **Interface**: click to change it. The choices are Original, Glass, Aero, Chunky and Notebook. The modern ones redraw every in-game screen and window in their own style. In a school, change it under Options (the Settings window's ST-Neo tab), and it switches at once.
- **Play the original intro**: off by default. When on, ST-Neo plays the original's logos and intro film from your game before the main menu.
- **Re-import the game files**: see "Import again" above.
- **Export logs**: saves the game's logs in Downloads, for a bug report.
- **Mods...**: the Mods list: turn mods on and off, change their order and, with the config wheel, their settings.
- **Check for updates**: asks GitHub for the latest release. If it is newer than yours, a prompt offers **Update**,
  **Later** or **Skip this version**. Nothing is sent about you or your game.

The main menu also checks by itself, at most once a day, and shows the same prompt (not for a version you skipped).
Nothing downloads until you press **Update**. Then:
- **Android**: the new APK downloads and Android's installer opens; confirm there. The first time, Android asks
  you to allow ST-Neo to install apps: allow it, come back and press **Install**. Your games and import are kept.
- **Windows and Linux**: the new program downloads next to the old one, replaces it, and **Restart now** starts
  it. If ST-Neo's folder can't be written to, the button opens the download page instead.
- **macOS**: the button opens the download page.

Every download is checked against the size and SHA-256 GitHub lists for that release before it is used.

Settings are saved as soon as you change them.

## Multiplayer

Up to four players can share a school over the network. The host opens it from Settings > ST-Neo > Multiplayer...
in a school (modern interface); the others join from Settings > Multiplayer... on the main menu with the host's
address. The host's computer must let in UDP port 24680. See `docs/multiplayer.md`.

## Controls

Mouse:

- **Left-click** a building, student or staff member to select it. Click empty ground to clear the selection.
- **Double-click** a building with an inside to go in.
- **Mouse wheel**: zoom in and out.
- **Middle button, drag**: move the view.
- Move the mouse to the **edge of the window** to move the view.
- **Right-click**: turns a building you are placing. It also cancels a hire, a move or painting.

In a modern interface (see [modern_ui.md](modern_ui.md)):

- **Paths** (the build rail's button): opens the paths card. Pick a path or a lawn, then paint on the ground.
  **Clear Area** erases paths and lawns. A paint bar at the bottom shows the stroke's tiles and cost, and its **Done** button
  ends painting.
- **How a drag paints** (the paths card's Brush / Line / Area / Smart tabs, and the original Paths menu's bottom row):
  - **Brush** (Free Brush) paints under the pointer as you drag.
  - **Line** (Line Snap) paints a straight line along the grid, from where you pressed.
  - **Area** fills the rectangle between where you pressed and where you let go.
  - **Smart** (Smart Paths) finds the shortest route between the two ends that goes round buildings and runs along
    the paths you already have.

  Line, Area and Smart show the cells while you drag and paint them when you let go. A finger and a controller's
  held **A** work the same way.
- **School** (the round button in the top bar): opens the school's staff, students and buildings lists, with their
  filters. Click a row to select that person or building. The window closes and the view moves to it.
- **School report**: click the school's name or its stars.
- **Ticker pin**: when the ticker's message is about a building, a pin button shows on the ticker. Click it to move
  the view to that place.

Keyboard:

- **Arrow keys**: move the view (while the mouse is over the school).
- **Q** and **E**: turn the view 90 degrees. Inside a building, they switch camera.
- **Space**: pause or resume the game.
- **Esc**: closes the open window (in a modern interface, the open building card too), ends painting, or cancels what
  you are placing. With nothing open it opens Options (the Settings window in a modern interface).
- **B** Buildings, **D** Objects, **T** Landscape, **P** Paths, **S** Hire Staff: the original's menu letters. In a
  modern interface B opens the building cards, D the Grounds card, P and T the paths card on Paths and on Lawns,
  and S the hire window. **1**, **2** and **3**: the three game speeds.
- **H**: message history. **O**: objectives.
- In a modern interface: **L** opens the School window, **R** the school report, and **F** moves the view to the
  place the ticker's message is about.
- **M**: move the selected building or student. **Backspace**: sell the selected building or fire the selected student, when the panel offers it.

### Controller

Xbox and Steam Deck controllers are supported. Any other pad (PlayStation, Switch, generic) works too and shows Xbox
button icons. Pads also work on Android phones. Button icons show while you play with the pad and go away as soon as
you move the mouse or press a key.

The pad plays the whole HUD. Tables below name the original interface's buttons; a modern interface has the same layout (see below):

| Button | What it does |
|---|---|
| **X** | Opens the top-left buttons' menus: Buildings, Objects, Landscape, Paths, Hire Staff. Press **X** again to close the menu. |
| **Y** | Opens the top-right buttons' menus: Staff, Students, Buildings list, Graphs, Options. |
| **LB** / **RB** | With a menu from X or Y open: close it and open the previous or next menu in that group. |
| **D-pad** or **left stick** | Moves the highlight through the open menu. |
| **A** | Presses the highlighted item. |
| **B** | Back: closes a drop-down (a building's sizes, a landscape family), then the menu. |
| **D-pad down + X** | Cycles a highlight through the bottom-right buttons: Objectives, History, and Full Screen when a building is selected. **A** presses the highlighted one, **B** drops the highlight. |
| **D-pad down + Y** | Cycles a highlight through Pause, 1x, 2x, 4x and Newspaper. **A** presses, **B** drops. |
| **View** (Back) | Pause or resume, as Space does. |
| **Menu** (Start) | Esc: closes the open window, or opens Options. |

The highlighted item shows its tooltip. Small icons by the buttons show which pad button opens a group, and **LB** /
**RB** and **A** / **B** appear by the open menu.

In the world, with no menu open:

| Button | What it does |
|---|---|
| **Right stick** or **d-pad** | Move the view. |
| **LB** / **RB** | Turn the view. |
| **LT** / **RT** | Zoom out and in (hold to repeat). |
| **Left stick** | Moves the pointer (see below). |
| **A** / **B** | Left click / right click at the pointer. |

While a menu is open, or a highlight shows, the pad belongs to the menu: the d-pad, bumpers, **A**, **B** and the
left stick do not move the view or the pointer.

**Placing, hiring and painting.** When a menu item starts placing a building or decoration, hiring a teacher or other
staff, painting a path, lawn or flowers, moving a building or a person, or the bulldozer, the pad works at the **centre of the screen**, marked by a
small cross. The stick and d-pad move the view under it, and the ghost follows.

| Button | Placing | Hiring | Painting | Moving, bulldozer |
|---|---|---|---|---|
| **A** | Place | Hire here | Hold it and move the view to paint | Drop it, or sell what is under the cross |
| **B** | Cancel | Cancel | End painting | Cancel |
| **Y** | Turn the building | | | |
| **X** | Place and keep placing | | | |

The left stick moves the view too, while a tool is on. The bumpers and triggers still turn and zoom.

**Other details**

- **Controls popup.** Whenever the game is paused with a controller connected, a panel lists these controls with your
  pad's icons (in the original interface, a dark green box on the right; in a modern interface, a window). **B**
  hides it until the next pause, and resuming closes it. The pause banner reads "press [View icon] to continue".
- **Button icons.** Settings, on the **ST-Neo settings** page (**Controller icons** in the original-style page, **Controller
  button icons** in a modern one): **Auto**, **Xbox** or **Steam Deck**. Auto uses Steam Deck icons on a Steam Deck
  or for a pad that calls itself one, and Xbox icons otherwise.
- **Save names.** With a pad, the Save Game name starts as the next free name ("NewSave", "NewSave 2" and so on), so
  **A** saves. To type your own: run through Steam and picking the name field opens Steam's on-screen keyboard; on an
  Android phone Android's keyboard opens; otherwise use a real keyboard.
- **Pointer.** The left stick moves a pointer that works everywhere the menus above don't: selecting buildings and
  people in the world, and every screen of the main menu and the modern interface. It wakes on the first pad input
  and steps aside as soon as the mouse moves.
- **Modern interface.** The same layout works there. **X** opens the rail's categories (Staff is the hire window) and
  **Y** the top bar's five buttons (School, Newspaper, Finances, Objectives, Options). The bumpers step through them,
  the d-pad or left stick moves a focus ring (in each theme's accent) through the open card or window, **A** presses and
  **B** closes it. D-pad down + **X** cycles Objectives and the message history; d-pad down + **Y** the pause and speed
  buttons and Newspaper. Icon badges sit by the rail, the top bar and the open card. The ring and badges only show once
  you use the pad, and go when the mouse moves. Windows for a clicked student, staff member or building are still
  the pointer's: **A** on the world opens them and the left stick reaches their buttons.

**Steam Deck.** Run ST-Neo through Steam, in Game Mode or as a non-Steam shortcut (add it to your library). Steam
Input then gives it an Xbox-style pad, which is what the layout above expects, and Steam's keyboard opens for save
names. The Deck's trackpads move the mouse, which also works. There was no real Steam Deck to test on: the layout is
checked with simulated pad input and renders at 1280x800.

### Touch (Android and touchscreens)


- **Tap**: what a left click does. **Double-tap** a building to go in.
- **One finger, drag**: move the view. **Two fingers**: pinch to zoom, drag to move the view, twist to turn it 90 degrees.
- **Long press**: what a right click does (turn a building you are placing, cancel a hire or a move). On a button of
  the original screens, it shows the button's tip.
- **Modern interface**: the paint bar's **Done** button ends painting, its **Cancel** button stops a hire or a move, and the ticker's pin (a tap) moves the view to
  the place its message is about.
- **Placing a building**: tap where it should go, then **Place**. **Rotate** turns it, **Cancel** stops, and **Keep
  placing** places one after another.
- **Back** (Android): the same as Esc.
- On Android, ST-Neo starts in the modern Chunky look, which has the biggest buttons. Settings changes it.

## Known differences from the original

Things we know are missing or different:

- **Modern interface**: the newspaper has no pictures, a coupon is bought with one click, and the main menu keeps the original's look.
- **Challenges** open a little further away than in the original. The Day 0 bus is not drawn.

## Troubleshooting

### The import fails

- **"Failed to open source"** or **Errors** in the box: you picked the wrong thing. A disc folder has `data1.hdr`. An installed copy has a `Data` folder. An image must be an `.iso`, a `.bin`, or a `.cue` with its `.bin` beside it, or a `.zip` holding a disc image or an installed copy's `Data` folder. A compressed image in a zip is unpacked first, which needs about the image's size in free space.
- **A damaged image**: the box lists the files that failed. The full list is in `import/report.json` (see "Where ST-Neo keeps its files"). Copy the disc again, or make a new image, then import again.
- With errors, the main menu does not open by itself. Fix the cause, then click **Import again**.

### The music stops

That is the original's way: from the first school day on, the music plays for about 30 seconds as each day
begins, then fades out until the next day. Day 0, before the bus comes, plays music throughout, and a disaster
plays its own theme. ST-Neo follows the disc's own music script.

### Linux: the game does not start

ST-Neo uses Godot's default renderer, which needs Vulkan. Install your graphics card's Vulkan driver. If you cannot, start ST-Neo with the OpenGL renderer:

```
./ST-Neo.x86_64 --rendering-method gl_compatibility
```

### Windows or macOS blocks the start

See the steps in "Download and start" for your system. The build is not signed, so you only need to confirm once.

### Report a bug

Report bugs on the [GitHub issues page](https://github.com/TheDWz/ST-Neo/issues). Say what you did, what you expected to happen, your system, and any error text on the screen. ST-Neo writes a log of each session to `logs/latest.log` in its user folder (see "Where ST-Neo keeps its files"), with a line at the end of every school day. When it starts, the previous session's log becomes `logs/log-<date and time it started>.log`, and the five newest of those are kept. Attach the log of the session where the bug happened. Do not attach game files.
