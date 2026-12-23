# Healthy Athlete

Native iOS workout logger (SwiftUI + SwiftData, iOS 17+). v1 logs workouts you already do; programming and periodization come later. Weights are in pounds.

Built on Linux, compiled and shipped by GitHub Actions to TestFlight. No Mac involved.

## v1 features
| Feature | Where |
|---|---|
| Templates (exercises, sets × rep range, rest), reorder, edit | Workout tab → Templates |
| Workout in progress above the tab bar on every tab (iOS 26.2+), or as a card on the Workout tab before that | `WorkoutAccessory`, `LiveWorkoutCard` |
| Look: color wash per tab, Liquid Glass only on floating controls with a blur fallback before iOS 26 | `Theme` |
| One panel for the set you're on: plan, today's sets, rest timer, logger. The other exercises are a tap away | `ActiveWorkoutView`, `ExerciseCard` |
| One-tap set logging, prefilled from today's previous set / last time / the coach's target | `SetComposer` + `AthleteKit/Prefill` |
| Weight, reps and RIR wheels that tick as they spin; tap the middle for a keypad with no cursor | `Wheel`, `Inputs`, `AthleteKit/NumberEntry` |
| Reps suggestion when you change the weight, trophy on your best set yet | `AthleteKit/Strength` |
| Finishing an exercise opens the next one | `AthleteKit/NextUp` |
| Last time's sets beside today's, set by set | `ExerciseCard` |
| Rest timer starts automatically, −15 / +15 / skip, last set's clock time, notification that names the next exercise | `RestIsland`, `RestNotifications` |
| Pinned form cue (always shown) + one-time "next time" note | Exercise ⋯ → Notes & history |
| Mid-workout edits (sets, reps/rest, swap, add, remove, reorder) → **Just today** or **Today + update template** | Exercise ⋯ menu |
| Warm-up sets (excluded from "last time" and prefill) | Warm-up toggle |
| Live Activity on the Lock Screen and in the Dynamic Island: change weight, reps and RIR, log the set, −15 / +15 rest, without unlocking | `HealthyAthleteLive`, `LiveWorkout`, `Shared/WorkoutActivity` |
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
  Model/LiveWorkout.swift   The open exercise and the next set's numbers, shared by the workout screen and the Live Activity
HealthyAthleteLive/         Widget extension that draws the Live Activity
Shared/                     The activity's data and its button intent, compiled into both
HealthyAthleteUITests/      UI tests + screenshot tour (run in CI on the Simulator)
.github/workflows/ios.yml   CI: unit tests → UI tests + screenshots → TestFlight upload
ci/ExportOptions.plist      App Store Connect export settings
```

## Develop (Linux)
```bash
export PATH=/opt/swift/swift-6.1.2-RELEASE-debian12/usr/bin:$PATH
swift test --package-path AthleteKit --scratch-path "$TMPDIR/athletekit-build"
```
SwiftUI/SwiftData code can only be compiled in CI. Put `[ui]` in a commit message to also run the UI tests on an iPhone Simulator and get a `screenshots` artifact, so the UI can be checked before anyone installs the build.

## CI → TestFlight
Built entirely on GitHub-hosted macOS runners; signing material lives only in GitHub Actions secrets.

- **Push to `main`** → one job: AthleteKit unit tests → archive → sign (Xcode cloud signing via the App Store Connect API key) → upload to TestFlight. ~12–15 min, then Apple processing (5–30 min). Doc-only pushes (`*.md`) don't build.
- **UI tests + screenshots** (plus the unit tests) on pull requests, manual dispatch (`ui_tests`), or a commit message containing `[ui]`.
- Without the ASC secrets the ship job does an unsigned Simulator build, so compile errors still show up.
- Newer pushes cancel an in-flight build on the same branch.
- Build number = `run_number * 10 + run_attempt`.

Required repository secrets: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64` (App Store Connect API key, Admin role, base64 of the `.p8`) and `APPLE_TEAM_ID`. The App Store Connect app record must exist for bundle ID `com.juanbenavides.healthyathlete`.

## Data
- Stored on the device (SwiftData, `cloudKitDatabase: .none`). Deleting the app deletes the data.
- **Optional live sync (Home → cloud button → Coach sync).** Off until you pair with a one-time code from a companion server. After that, every save is mirrored there within about a second, so a coach can follow along mid-workout. Covered: all exercises, plus workouts started after pairing (no backfill).
  - Design: `CoachSync` never needs calls from screens. After every SwiftData `didSave` (plus a 20 s timer while the app is open), it snapshots everything in scope. `AthleteKit/SyncEngine` diffs that against a ledger of what was already queued: new or changed records become upserts, and vanished ones become tombstones. Ops go to an outbox file (Application Support/`coach-sync.json`) that coalesces repeat edits of the same record and flushes in batches of ≤500, with 2→60 s backoff. A record the server refuses (400/413/422) is narrowed down by halving the batch, then set aside so the rest go out; "Send now" and the next launch retry it. If the server revokes the login, "Pair again" keeps the queue and re-sends everything in scope. Going to the background requests extra time to finish sending.
  - Wire format: `POST /api/ops {"ops":[{kind, id, updated_at (epoch ms, strictly increasing), deleted, data}]}`, with a Bearer device token stored in the Keychain (after-first-unlock, this device only). Field names are pinned by `SyncTests`.
  - Plain `http://` is allowed only for local-network servers (ATS `NSAllowsLocalNetworking`).
- **Coach plan (server → app).** On launch, on every return to the foreground, after pairing and on "Send now", the app fetches `GET /api/plan`. A new rev is mirrored into **From Coach** templates (`WorkoutTemplate.coachKey` = the plan's stable key) by `CoachPlanApply`, and the coach's version wins: those templates are rewritten completely. Your own templates are never touched, and workouts dropped from the plan are deleted while sessions keep their history. Exercises are matched by name (`ExerciseName.key`, case- and whitespace-insensitive), so "last time" stays connected. Per-exercise targets (`targetWeight/Reps/RIR/Note` on template and session items) are copied into the workout at start and shown as `Coach: 190×8 @1` above "Last time" (`Format.coachTarget`). Swapping an exercise clears its target. Disconnecting turns Coach templates into ordinary ones; reconnecting to the same server takes the unedited ones back.
- Models follow CloudKit's rules, so iCloud sync / sharing can be turned on later without a rewrite.
- Deleting an exercise keeps its history: session items keep a name snapshot.
