# Healthy Athlete

Native iOS workout logger (SwiftUI + SwiftData, iOS 17+). v1 logs workouts you already do; programming and periodization come later. Weights are in pounds.

Built on Linux, compiled and shipped by GitHub Actions to TestFlight. No Mac involved.

## v1 features
| Feature | Where |
|---|---|
| Today's workout, ready to start: from days in workout names ("Wed · Leg Pull"), else what you usually do on that weekday | `TodayCard`, `TodayPick` |
| Templates (exercises, sets × rep range, rest), reorder, edit | Workout tab → Templates |
| Workout in progress above the tab bar on every tab (iOS 26.2+), or as a card on the Workout tab before that | `WorkoutAccessory`, `LiveWorkoutCard` |
| Look: color wash per tab, Liquid Glass only on floating controls with a blur fallback before iOS 26 | `Theme` |
| One panel for the set you're on: plan, today's sets, rest timer, logger. The other exercises are a tap away | `ActiveWorkoutView`, `ExerciseCard` |
| One-tap set logging, prefilled from today's previous set / last time / the coach's target | `SetComposer` + `AthleteKit/Prefill` |
| Upcoming sets show their numbers; tap one to change it ahead of time, and it's waiting on the wheels and the Live Activity when you get there | `ExerciseCard`, `UpcomingSetSheet`, `AthleteKit/UpcomingSets` |
| Weight, reps and RIR wheels that tick as they spin; tap the middle for a keypad with no cursor | `Wheel`, `Inputs`, `AthleteKit/NumberEntry` |
| Plate calculator on exercises loaded with plates (told by name, or set per exercise): what goes on each side for the weight on the wheel, using the plates you have. Also on the Live Activity | `PlateViews`, `AthleteKit/Plates` |
| Reps suggestion when you change the weight, trophy on your best set yet | `AthleteKit/Strength` |
| Finishing an exercise opens the next one | `AthleteKit/NextUp` |
| Machines per exercise: switch mid-workout, and last time, suggestions and records stay separate for each one | `MachineSheet`, `AthleteKit/Machines` |
| Last time's sets beside today's, set by set | `ExerciseCard` |
| Rest timer starts automatically, −15 / +15 / skip, last set's clock time, notification that names the next exercise | `RestIsland`, `RestNotifications` |
| Pinned form cue (always shown) + one-time "next time" note | Exercise ⋯ → Notes & history |
| Mid-workout edits (sets, reps/rest, swap, add, remove, reorder) → **Just today** or **Today + update template** | Exercise ⋯ menu |
| Warm-up sets (excluded from "last time" and prefill) | Warm-up toggle |
| Live Activity on the Lock Screen and in the Dynamic Island: change weight, reps and RIR, log the set, −15 / +15 rest, without unlocking | `HealthyAthleteLive`, `LiveWorkout`, `Shared/WorkoutActivity` |
| Recap when you finish, kept in History: new records and a graph per exercise of your best set in each workout | `RecapView`, `AthleteKit/ExerciseProgress` |
| History per session and per exercise, edit or delete any logged set | History / Exercises tabs |

Planned next: log a set by voice from the Live Activity ("6 reps at 145").

### Possible later: procedural exercise animations
Idea from Repio ([thread](https://x.com/kostyabash/status/2126234542465863797)): instead of GIFs or videos, every exercise ships as a tiny motion file (1–3 KB of joint keyframes plus equipment), and the app draws a rotatable 3D mannequin at runtime. Repio fits 80 exercises in about 200 KB. Not scheduled.

Our version, if we build it:
- **No Metal.** Skeleton math (forward kinematics, keyframe smoothing, camera projection) goes in `AthleteKit` so it's tested on Linux. The phone draws depth-sorted shaded capsules in SwiftUI `Canvas` with drag-to-rotate. Fallback if that looks too flat: SceneKit, using the same motion files.
- **Browser preview** of the same motion files, so movements can be checked without a CI round-trip.
- **Variants by parameter:** one motion with settings for bench angle, implement and grip/stance width (flat, incline and decline press come from one definition).
- **Tied to app data:** plays at the template's tempo, tints target muscles, shows the pinned form cue at the matching moment (e.g. at the bottom of a squat). Animates only during the active set and pauses during rest and in the background.
- **Steps:** (0) prototype squat, bench and deadlift with the format, AthleteKit tests and browser viewer; (1) iOS player on the exercise detail page and the live card; (2) cover every exercise in the templates, plus a picker for custom exercises; (3) optional: turn a phone video into a motion file with pose detection (MediaPipe).
- **Open questions:** neutral mannequin or app-colored figure; whether muscle tint and form cues are in the first version.

## Layout
```
project.yml                 XcodeGen spec (the .xcodeproj is generated, not committed)
AthleteKit/                 Pure-Swift logic: prefill, last-time, rest, plan edits, formatting
  Tests/                    Unit tests (run on Linux and macOS)
HealthyAthlete/
  Model/Models.swift        SwiftData models (CloudKit-ready: defaults everywhere, optional relationships)
  Model/WorkoutActions.swift  All workout writes (start/log/finish/edits)
  Model/DemoData.swift      Sample data for `-demo` launches (UI tests, screenshots)
  Views/                    SwiftUI screens
HealthyAthleteTests/        tests that need UIKit, such as the wheels (run in CI on the Simulator)
