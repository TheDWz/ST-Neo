# Multiplayer

Up to four players share one school over the network, connecting straight to the host's IP address. The full design is in https://github.com/TheDWz/ST-Neo/blob/main/docs/multiplayer.md.

## Playing

- **Host:** in a school, open **Settings > ST-Neo > Multiplayer...** (modern interface) and press **Open to
  Multiplayer**. The window lists the addresses guests can use and who has joined.
- **Guest:** on the main menu, open **Settings > Multiplayer...**, type the host's address (`192.168.1.20`, or
  `address:port` for another port) and press **Join**. The host's school opens.
- Everyone needs the same ST-Neo version, a game-file import from the same importer version, and the same mods.
  A guest who differs is told what differs and not let in.
- Only the host saves the school. When the host closes it, guests are told and keep playing
  their copy alone; it isn't autosaved, so save it to keep it.

### The network

- The host listens on **UDP port 24680**.
- On a home network nothing else is needed, unless the host's firewall blocks the port. On Fedora and Nobara:
  `sudo firewall-cmd --add-port=24680/udp` (add `--permanent` to keep it). On Windows, allow ST-Neo when the
  firewall asks.
- Over the internet, the host forwards UDP 24680 on their router to their computer and gives guests their public
  address. ST-Neo has no relay or NAT punching.

### Speed and pausing

- Only the host changes the speed.
- The host can pause and unpause at any time.
- A guest can pause, and unpause only a pause they made. If they leave while it's paused, the pause is the host's.
- The host's **Guests may pause** switch takes pausing away from all guests.
- A guest whose pause or speed request is refused is told why where the ticker is, on their screen only.
- A guest reading the newspaper doesn't pause the game for everyone; the host's does.

### The activity log

Every player action is logged with the day and the player's name ("Day 3 · Alex placed Small Math ($1,500)"): building,
moving and selling, painting (one line per stroke), hiring and firing, the nurse, detention and expelling, created
students, bought events, disasters, story choices, pausing, and players joining and leaving. The log is saved with the
school.

## How it works (for modders and contributors)

The school's simulation is deterministic: the same school, stepped by the same real seconds at the same speed with the
same actions in between, ends up exactly the same, floats included (saves carry exact float bits). Multiplayer is
lockstep on that:

- **The host runs the game.** Each step of `WorldView.step()` is a tick: its real seconds, the speed, and the actions
  applied since the last tick. Ticks go to guests in batches about every 0.1 s.
- **Guests never move time themselves.** They play the host's ticks in order: apply the actions, set the speed, step.
- **Actions** all go through `WorldView._act(op, args)` (`WorldNet.apply` lists the ops). Offline and on the host they
  happen at once; a guest's go to the host, which checks their shape, applies them and sends them with the next
  tick. Refused actions are sent too: a refusal can post a ticker message, which guests must post as well.
- **People** are not simulated on guests. The crowd (`Crowd`) walks people with its own dice and feeds the school two
  things: which people stand outdoors (for the comments) and which cells walks enter (path wear). The host records both
  with each tick and guests replay them; guests show the host's figures (`CrowdMirror`), gliding each to its next
  place.
- **Hire candidates** are rolled from each player's own dice, not the school's, so looking at candidates changes
  nothing shared.
- **Checks:** every 5 s the host sends a checksum of the school. A guest whose school differs asks for a fresh copy and
  loads it ("Resyncing with the host..."), keeping its view where it was.
- **No system maths:** `log`, `sin`, `cos`, `randfn()` and `rotated()` round differently on Windows, Linux and phones, so
  the school's simulation must not use them (`Person._normal` and the tornado's aim show how). In 1.2.4 this made guests
  on another system resync at random as students enrolled. A PC with a phone (ARM) is still untested.

Code: `net/net_session.gd` (connection, handshake, messages), `scenes/world/world_net.gd` (actions, ticks, pausing,
the log), `people/crowd_mirror.gd` (guests' people). Tests: `tests/test_multiplayer.gd` (a host and a guest in one
process over localhost).

## Not done

- Guests see the host's people outdoors; inside a building they see their own copy's people there, which may stand
  differently.
- In the Original interface the in-game Options menu is the original's, so opening a school to multiplayer needs the
  modern interface. Joining works from either.

**For mods:** a code mod that changes the school must do it the same way on every player's machine. Changes made from the school's own signals (a day ended, a student enrolled) are safe: every player's school sends them at the same moment. Changes made from a player's own input or from the game's frame loop are not: they happen on one machine only, and the guests' schools drift until they resync.
