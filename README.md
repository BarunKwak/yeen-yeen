# yx

Two-sided conversation app for iOS 17+. v0 is a working prototype of the core conversation loop with
mock transcripts and fixed delays. No speech recognition, translation, networking or persistence yet.

## Run

1. Open `yx.xcodeproj` in Xcode 16 or newer.
2. Let Swift Package Manager resolve `lottie-ios` (the only dependency).
3. Pick an iPhone simulator and run.

The project uses Xcode's file-system-synchronized groups: anything dropped into `yx/` becomes part of
the target. If you ever need to regenerate the project, `project.yml` mirrors it for
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`xcodegen generate`).

## How it works

- `ConversationState` is the explicit state machine. Every transition lives in
  `ConversationState.next(hasMoreExchanges:)`; per-state timing is in `autoAdvanceDelay` and
  `countdownSeconds`.
- `ConversationViewModel` owns the state, runs the timers, and exposes `start()`, `end()` and
  `advance()` (the debug "skip" button). Views never decide what comes next.
- `ConversationView` splits the screen into two `FaceView`s. Side 2 is rotated 180°; the whole split is
  rotated again to follow the physical device orientation (interface orientation is locked to
  portrait), so side 1 always reads upright for the user and side 2 for the person across the table.
  Rotate the simulator with ⌘← / ⌘→ to see it.
- `Theme` holds placeholder colors/fonts. `SoundPlayer` and `LottieView` fail soft until real assets
  are added; see the comments at the top of each file for the expected filenames.

## Testing the loop

Tap **START** on side 1. The loop runs on its own: intro countdown → side 1 records → "WAIT ONE
MOMENT" on side 2 → transcript → side 2 "READY 3, 2, 1" → records → transcript → repeat → mahjong tile
fall → idle. The small outlined button bottom-left on side 1 shows the current state and skips to the
next one without waiting.
