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
  `ConversationState.next` (forward / Skip), `.retry` and `.failed`; per-state timing is in
  `autoAdvanceDelay` and `countdownSeconds`. The loop has no fixed length: it runs until side 1 taps
  **End Chat**.
- `ConversationViewModel` owns the state, runs the timers, and exposes the intents `start()`,
  `done()`, `retry()`, `skip()`, `skipTranscript()`, `end()`, plus `advance()` and `failCurrentTurn()`
  for the debug buttons. `phaseTimer` is the current state's nominal length; the seam ring reads it
  against the wall clock. `history` is collected for the coming summary screen but not rendered: only
  the current utterance is ever on screen. Views never decide what comes next.
- `SeamButton` sits on the hairline, half on each face. When idle it is a pile of five vector
  mahjong tiles spelling S·T·A·R·T (`MahjongTile.swift`); while a conversation runs it is a small
  neon ring that drains over the current phase (side 1 also sees the seconds left while a translated
  line is up); after a tap it becomes **End chat?** with Cancel / End Chat, so a stray touch can't
  end the conversation.
- Each turn: recording ends when that side taps **Done** (60 s safety cap) → processing (mock 1.5 s)
  → the line is shown large for 5 s → the other side's turn. If processing fails, that side sees an
  error with **Retry** (record again) or **Skip** (pass the turn).
- `ConversationView` splits the screen into two `FaceView`s. Side 2 is rotated 180°; the whole split is
  rotated again to follow the physical device orientation (interface orientation is locked to
  portrait), so side 1 always reads upright for the user and side 2 for the person across the table.
  Rotate the simulator with ⌘← / ⌘→ to see it. The faces paint edge to edge; `FaceInsets` maps the
  safe-area insets through that rotation so each face keeps its buttons clear of the Dynamic Island
  and home indicator.
- `Theme` holds placeholder colors/fonts. `SoundPlayer` and `LottieView` fail soft until real assets
  are added; see the comments at the top of each file for the expected filenames.

## Testing the loop

Tap the **S·T·A·R·T** tiles on the seam: intro countdown → side 1 speaks and taps **Done** → "Translating…" on
side 1, "正在翻譯… / 請稍候" on side 2 → translated line (5 s, or **Skip** on side 1) → side 2 "準備 3,
2, 1" → speaks and taps **完成** → translated line → back to side 1, until the ring is tapped and
**End Chat** confirmed → mahjong tile fall → idle. Leave a recording alone and it ends itself after
60 s. The mock script cycles, so the loop can run as long as you like.

Each face's buttons span its far edge, nearest that person's hand: **Done** / **完成** full width,
**Skip** + **Retry** (略過 / 重試) splitting the width on an error.

Debug controls (Debug builds only) sit top-left on side 1, under the seam: the outlined pill shows the
current state and skips to the next one without waiting; while processing, a red **fail** pill sends
that turn to the error state so you can try Retry / Skip on either face.
