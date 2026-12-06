# yx

Two-sided conversation app for iOS 17+. The conversation loop is real: each turn is recorded from the
microphone and sent, in one call, to an audio-capable OpenAI chat model that returns the transcript and
the translation. Without an API key the app replays a scripted conversation instead, so the UI can be
worked on without one. No persistence or summary screen yet.

## Run

1. Open `yx.xcodeproj` in Xcode 16 or newer.
2. Let Swift Package Manager resolve `lottie-ios` (the only dependency).
3. Pick an iPhone simulator and run. With no key configured a small `mock` tag appears next to the
   debug pill and the scripted lines play back.

### Real speech and translation

1. Copy `Secrets.example.plist` to `yx/Secrets.plist` (gitignored; the synchronized group bundles it).
2. Paste an API key from platform.openai.com into `OPENAI_API_KEY`. A ChatGPT subscription is not
   enough: the key needs API billing enabled. `OPENAI_MODEL` is optional and defaults to
   `gpt-audio-1.5`; any chat model that accepts `input_audio` works.
3. Run on a device or the simulator (the simulator uses the Mac's microphone). The first launch asks
   for microphone access.

Each turn costs one request with up to 60 s of 16 kHz WAV inline (about 32 KB per second). The key
is read from the app bundle, which is fine for your own phone; before anyone else installs a build,
put the call behind a small proxy and remove the key from the app (see `TODO(security)` in
`Secrets.swift`).

The project uses Xcode's file-system-synchronized groups: anything dropped into `yx/` becomes part of
the target. If you ever need to regenerate the project, `project.yml` mirrors it for
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`xcodegen generate`).

## How it works

- `ConversationState` is the explicit state machine. Every transition lives in
  `ConversationState.next` (forward / Skip), `.retry` and `.failed`; per-state timing is in
  `autoAdvanceDelay` and `countdownSeconds`. The loop has no fixed length: it runs until side 1 pauses
  it and taps **End Convo**. `paused` freezes any running state; `resumeTarget` says where Play
  picks up (an interrupted turn restarts from its recording step; a line that was already shown moves
  on to the next speaker).
- `ConversationViewModel` owns the state, runs the timers and the pipeline, and exposes the intents
  `start()`, `done()`, `retry()`, `skip()`, `skipTranscript()`, `pause()`, `resume()`, `end()`, plus `advance()` and
  `failCurrentTurn()` for the debug buttons. Entering a recording state starts the `AudioRecording`
  (`SpeechRecorder`, AVFoundation); leaving it stops the recorder; entering a processing state sends
  the audio through the `TranslationService` and advances on success or fails the turn on any error
  (network, no speech, unparseable reply; the reason is kept in `lastError`). `phaseTimer` is the
  current state's nominal length, for any view that wants to draw a countdown against the wall clock. `history` is collected
  for the coming summary screen but not rendered: only the current utterance is ever on screen. Views
  never decide what comes next.
- `TranslationService.swift` is the Foundation-only boundary: `RecordedAudio` in, `TranslatedTurn`
  (`transcript`, `translation`) out, plus `MockTranslationService`, which replays `MockExchange.sample`.
  `OpenAITranslationService` is the live implementation: one chat-completions call with the WAV as an
  `input_audio` part and a prompt that asks for `{"transcript", "translation"}` as JSON. Side 1's
  English is translated into standard written Chinese for Hong Kong (書面語, Traditional); side 2's
  Cantonese is transcribed as spoken and translated into natural English. The register lives in one
  prompt constant. `Secrets.swift` reads the plist and builds the live model
  (`ConversationViewModel.live()`).
- `SeamButton` sits on the hairline, half on each face. When idle it is the GO tile (`GoTile.swift`,
  built 1 : 1 from the `GO BUTTON` component in Figma: a 150 × 208 two-of-circles mahjong tile whose
  circles read G and O); during the intro countdown the seam is empty; from side 1's first turn on it is
  the **Pause** tile (`SeamTile.swift`, the `Pause` component from Figma: 100 × 100, two ink bars).
  During the short waits the same tile turns into a die with ink pips and counts 5-4-3-2-1 while a
  translated line is up (the tile pushes 5° to alternating sides between faces), with a soft click per face; it stays
  on Pause during the 3-2-1 before someone speaks, and still pauses on tap.
  Tapping it freezes the conversation (recorder stopped, round trip cancelled, timers stopped): both
  faces stay exactly as they were (`ConversationViewModel.pausedFrom` / `displayState`, including the
  countdown digit and any transcript card) under a glass layer that also swallows their taps, the
  glyph crossfades to **Play** (the `End` component's ink, 20% larger, centred), and a red
  **End Conversation** capsule hangs just below the tile on side 1's half. Play resumes; End
  Conversation goes to the end screen.
- Ending (`FloorTile.swift`): the cha chaan teng floor tile from the Figma `Tile` component (60 × 60,
  drawn natively in one `Canvas`) ripples in from the screen's physical top-left to the bottom-right,
  one diagonal of tiles every 55 ms, and stays. Over it, **Bye!** on side 1 and **拜拜!** on side 2 in
  the foundation red, each on a foundation-cream plate cut like the GO tile (20 pt corners, its two
  drop shadows), 70 pt closer to the hairline than the middle of its face. Each pops in from its own
  centre (a quick fade over a springy scale) so it settles just as the last tile lands; once landed, each plate rocks 5° and springs back like the seam
  tile between counts, every couple of seconds, alternating sides. Tapping either plate goes straight
  back to idle; left alone it goes after 10 s.
- Each turn: recording ends when that side taps **Done** (60 s safety cap) → processing (the round
  trip; 1.5 s in the mock) → the line is shown large for 5 s → the other side's turn. If processing
  fails, that side sees an error with **Retry** (record again) or **Skip** (pass the turn).
- `ConversationView` splits the screen into two `FaceView`s. Side 2 is rotated 180°; the whole split is
  rotated again to follow the physical device orientation (interface orientation is locked to
  portrait), so side 1 always reads upright for the user and side 2 for the person across the table.
  Rotate the simulator with ⌘← / ⌘→ to see it. Each face is exactly half the screen, so the hairline
  and the seam tile always coincide. The faces paint edge to edge; `FaceInsets` maps the safe-area
  insets through that rotation so each face keeps its buttons clear of the Dynamic Island and home
  indicator.
- `Theme` holds placeholder colors and the type. Nunito is the app typeface, bundled as a variable
  font in `yx/Fonts` (SIL OFL) and registered at launch in `YXApp`; Chinese stays PingFang HK, pinned
  at the nearest weight through the font's cascade list. Text takes its type from the ramp
  `Theme.TextStyle` (`.textStyle(_:side:)`), never a bare point size: hero 132 (countdown digit),
  display 88 (Hello / Bye), tile glyph 48 and tile index 34 (the GO tile), headline 36 (every phase
  headline), body 22 on side 1 / 26 on side 2 (copy and dimmed secondary lines; PingFang sets smaller
  than Nunito, so side 2 gets 4 pt), button 18, label 15 (speaker, caps, tracked), token 13 (Turn).
  Weights come in three bands: 900 for what announces (hero, display, glyphs, headline), 600 for what
  is read (body and the transcript ladder 56 → 28, which is body's fluid extension), 700 for what is
  tapped or tagged (button, label, token). A "Type specimen" preview in `Theme.swift` shows every
  level per face. Face buttons (Done, Skip, Retry) are full width with 20 pt corners, 24 pt in
  from the long edges and 12 pt in from the face's outer edge, each on top of that edge's safe-area inset
  (so both bars sit the same distance from their hardware):
  foundation green / cream for primary on cream, cream / green for primary on green, green 8% / cream
  12% for secondary. Holding any of them darkens the fill about 11% and shrinks it to 98% over 100 ms
  (`FaceButtonStyle`), so a pressed button reads as pushed in rather than greyed out; the tile-style
  buttons (GO, Pause / Play, End Conversation, the Bye plates) keep their sink and take the same shade
  (`TilePressStyle` + `tilePressShade`). `LottieView` (unused since the tile ripple replaced the mahjong fall) fails soft until real assets are added.
  `SoundPlayer` plays the bundled cue named after each `SoundPlayer.Cue` and synthesizes a plain
  stand-in for any without a file. `clack.caf` (one real mahjong clack) plays on the touch-down of every
  button; `shuffle.caf` (real tiles, cross-faded to loop seamlessly) plays only on End Conversation and
  loops for as long as the end screen is up, fading in and out; the countdown, tick and recording
  cues are unchanged. Both are cut from the raw recordings in `tools/sound-source/` by
  `python3 tools/process_sounds.py` (needs ffmpeg and numpy): rumble filtered out, the clack trimmed to
  the hit with its 2 to 5 kHz click lifted, and both matched to the same loudest-100-ms level.
- `SpeechRecorder` meters the microphone while recording; the bars under the mic follow the level and
  a recording that never rises above the noise floor is reported as "Couldn't hear that" without a
  round trip. Service failures (network, HTTP, bad reply) say "Couldn't translate that" instead.

## Testing the loop

Tap the **GO** tile on the seam: intro countdown → side 1 speaks and taps **Done** → "Translating…" on
side 1, "正在翻譯… / 請稍候" on side 2 → translated line (5 s, or **Skip** on side 1) → side 2 "準備 3,
2, 1" → speaks and taps **完成** → translated line → back to side 1, until side 1 taps the **Pause**
tile and then **End Conversation** → the floor tiles ripple in under **Bye! / 拜拜!** → idle (tap a Bye plate to skip the wait). Leave a recording alone and it ends itself after
60 s. In mock mode the script cycles, so the loop can run as long as you like.

Each face's buttons span its far edge, nearest that person's hand: **Done** / **完成** full width,
**Skip** + **Retry** (略過 / 重試) splitting the width on an error. On every running phase the content
starts 100 pt below the hairline (50 pt of seam tile, 50 pt of air) on both faces, and keeps at least
20 pt clear of those buttons; only the idle and ending headlines are centred. The bar is only reserved
while a button is there, so a face without one (side 2 under a translated line) can use that room,
down to the same 12 pt-plus-inset clearance the buttons keep. The translated-line card always fills
that room, one standard size, with the speaker label pinned at the top and the line top-aligned under
it. The type cascades with length: a word or two is set at 56 pt, and each longer line steps down
(50, 44, 38, 33, 28 pt) as soon as the size above would no longer fit; past 28 pt the text shrinks to
80%, and only then does it scroll inside the card (a short fade at the bottom edge); it is never cut
off.

Debug controls (Debug builds only) sit top-left on side 1, under the seam: the outlined pill shows the
current state and skips to the next one without waiting; while processing, a red **fail** pill sends
that turn to the error state so you can try Retry / Skip on either face. When a real turn fails, the
error text shows under the pills while the failed state is up.
