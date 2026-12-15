# Storylines

A mod can tell stories about the students: a line on the ticker, a choice in a popup, a newspaper story, with
money, stats, disasters and unlocks as the outcome. Each story is one JSON file in the mod's `stories/` folder. The
example is `mods/examples/example-content/stories/robot_club.json`.

```json
{
	"id": "robot-club",
	"steps": [
		{"id": "wish", "trigger": {"day": 2}, "who": {"pick": "student"},
		 "show": {"ticker": "{name} keeps sketching robots in class. A robot club at {school}, maybe?"}},
		{"id": "offer", "trigger": {"all": [{"after": "wish"}, {"built": "ExampleRoboticsLab"}]},
		 "show": {"popup": {"title": "A Robot Club?", "text": "Parts come to $500. Will {school} fund it?",
		   "choices": [{"label": "Fund the club ($500)", "next": "funded"}, {"label": "Maybe next year", "next": "declined"}]}}},
		{"id": "funded", "effects": [{"money": -500}, {"stat": "happiness", "add": 10, "to": "students"}],
		 "show": {"ticker": "The Robot Club is open! {name} is first through the door."}},
		{"id": "declined", "effects": [{"stat": "happiness", "add": -5, "to": "who"}]},
		{"id": "first-robot", "trigger": {"after": "funded", "days": 3},
		 "show": {"newspaper": {"headline": "Robot Club Rolls Out Its First Robot", "text": "Led by {name}..."}}}
	]
}
```

## How a story runs

At the end of each school day, every step of every story is checked once, in file order. A step whose trigger
holds (and whose `who` finds someone) **fires**: its effects apply, then its text shows. A step fires once, unless it
says `"once": false`; a repeating step fires at most once a day. The other way a step fires is as the `next` of a
popup choice, at once. Story ids must be unique; a later mod's story with the same id replaces an earlier one.

A step: `{"id", "trigger", "who", "show", "effects", "once"}`. Only `id` is required.

## Triggers

| Trigger | Holds when |
|---|---|
| `{"day": N}` | Day N has come. |
| `{"every_days": N}` | Day N, 2N, 3N... (with `"once": false`). |
| `{"stat": "happiness", "below": 40}` (or `"above"`), `"of": "school"` or `"who"` | The students' average (or the story's person) is below/above it. Stats: `academics`, `athletics`, `obedience`, `happiness`. |
| `{"built": "<UniqueName or id>"}` | Such a building stands. |
| `{"hired": "<staff Type or id>"}` | Such a staff member works there. |
| `{"event": "tornado"}` | A `tornado`, `earthquake`, `hurricane` or `fire` happened since the last day end. |
| `{"after": "<step id>", "days": N}` | That step fired, at least N days ago (default 0). |
| `{"chance": 0.1}` | A 10% roll at each check. |
| `{"setting": "<key>", "is": <value>}` | The story's mod has that setting ([Mod Format](Mod-Format#settings)) at that value: let the player turn a story on or off. |
| `{"all": [ ... ]}` | Every trigger in the list holds. |

A step with no trigger fires only as a popup choice's `next`.

## Who the story is about

- `"who": {"pick": "student"}` or `"staff"`, optionally with `"type"` (a student or staff type) and limits like
  `"min_academics": 60` or `"max_happiness": 30`: a random matching person, remembered for the rest of the story.
- `"who": "same"`: the person an earlier step picked.

If nobody matches, or the person has left the school, the step waits for a later day.

## What a step shows

Text may use `{name}` (the story's person) and `{school}`.

- `{"ticker": "text"}`: a line on the ticker.
- `{"popup": {"title", "text", "choices": [{"label", "next"}]}}`: a window with up to 3 choices, in either
  interface. The player must pick one; its `next` step fires. No choices: an OK button.
- `{"newspaper": {"headline", "text"}}`: a story in the next issue of the School Gazette.

## Effects

- `{"money": N}`: add N dollars (negative takes them away).
- `{"stat": "happiness", "add": N, "to": "who"}` or `"to": "students"`: change the person or every student (0 to 100).
- `{"event": "tornado"}`: start a disaster (`tornado`, `earthquake`, `hurricane`).
- `{"unlock": "<UniqueName>"}`: the building no longer needs its prerequisites.

## Saving and mistakes

A story's progress, its person and any popup waiting for a choice are saved with the school. A file with a mistake
is skipped whole and the reason (file, step, what is wrong) is printed in the game's log; the other stories run.
Names in `built`, `hired` and `type` are not checked, so a typo means the step never fires.
