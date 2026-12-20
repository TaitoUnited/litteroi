# Litteroi

Finnish and English meeting transcription for macOS, fully on-device. Swift package: `LitteroiCore`
runs Whisper large-v3 through WhisperKit and labels speakers with SpeakerKit (pyannote community-1),
both from `argmaxinc/argmax-oss-swift`. `litteroi-cli` runs the pipeline on audio files.
`LitteroiMeetings` knows the meeting folders and deletes old audio. `LitteroiWatch` tells from Core
Audio when a call app holds the mic. `CSpeexDSP` is SpeexDSP 1.2.1's echo canceller, vendored
from github.com/xiph/speexdsp under its BSD licence. `src/App/` is the Mac app, which only
records, and `LitteroiWatcher`, a launch agent inside it that records every call with the screens
until it ends, with a menu bar icon while meetings wait for the skill. `src/skill/` is the
`litteroi` skill for Claude Code, which transcribes the recordings and finishes them with Claude:
it asks the user who each speaker is, then writes the corrected transcript and the minutes.
[docs/design.md](docs/design.md) holds the decisions behind it, and [docs/usage.md](docs/usage.md)
says how a person installs and uses it.

Everything but `README.md` and the licences is in `src/`, and the commands below run from the
repository's root.

## Commands

- Build: `swift build --package-path src`
- Test: `swift test --package-path src`
- App project: `xcodegen generate --spec src/App/project.yml` writes
  `src/App/Litteroi.xcodeproj`, which git ignores; `src/App/project.yml` is the source.
- App build: `xcodebuild -project src/App/Litteroi.xcodeproj -scheme Litteroi -configuration
  Release -derivedDataPath src/.build/xcode build`
- App install: `ditto src/.build/xcode/Build/Products/Release/Litteroi.app
  ~/Applications/Litteroi.app`, so Spotlight finds it with "litteroi". The app holds
  `litteroi-cli` in `Contents/MacOS`. Check first that `pgrep -x Litteroi` finds no recording in
  progress. Then `pkill -x LitteroiWatcher` has launchd start the new watcher, and
  `~/Applications/Litteroi.app/Contents/MacOS/Litteroi --register-watcher` registers it on a Mac
  where it never ran, without recording, and again when the new build is signed another way, such
  as a local build over a release.
- Release: `src/scripts/release.sh` publishes the GitHub release `litteroi-<build>`, the build
  being the number of commits on main. It holds `Litteroi.zip`, signed with Developer ID, notarized
  and stapled, which `src/scripts/update.sh` installs. It runs only on a pushed main with no local
  changes, and needs Xcode signed in to the team's account and a notarytool profile named
  `litteroi`. The first release also changes the Install section of docs/usage.md from the build to
  `src/scripts/update.sh`.
- Signing: `src/App/Signing.xcconfig` signs ad hoc; the untracked `src/App/Signing.local.xcconfig`
  names a development certificate, so macOS keeps the microphone permission across builds. A build
  signed with another certificate matches none of the old grants: macOS asks again for the
  microphone and system audio and replaces those, but keeps the old screen recording grant, which
  System Settings still shows as on, and asks at every recording, which then has no screen video.
  The TCC log says `Failed to match existing code requirement` for `kTCCServiceScreenCapture`.
  After a signing change, `tccutil reset ScreenCapture fi.taitounited.litteroi` removes that grant
  so the next recording can ask for a new one.
- The recorders need the microphone, system audio recording and screen recording permissions,
  so the app is launched by a person, not from a session.
- Transcribe: `src/.build/debug/litteroi-cli <mic.wav> [--call <call.wav>] --output <folder>`
  writes `transcript.md` and `transcript.json`. Without `--call` the mic track is split by
  speaker; with it the mic track carries the user's first name, from macOS, and only the call track
  is split. Given a meeting folder under `~/Litteroi` instead, it transcribes that meeting's tracks into the folder.
  A meeting held in one room beside a call, whose mic holds two or more voices while the call is
  silent, is split from the mic track alone, and its transcript says so under its title. When the
  call track holds sound for a tenth of the recording or more, as with a colleague beside the user
  muted in the call, the nearest voice must also be 3 dB above the others (docs/design.md).
  A meeting whose room was on the call through another device, such as a speakerphone on a
  colleague's computer, so that the call track repeats the mic 0.1 s to 2 s later, is transcribed
  from the call track alone, and its transcript says so too.
- Live: `litteroi-cli live [<meeting folder>]` transcribes the meeting being recorded, or the one
  given, into its `live.md` while the mic track grows, about half a minute behind and without
  speakers, prints each line too, and stops once the recording has. `--from <second>` picks up
  midway and appends, and `--output <file>` writes elsewhere. The meeting stays `litteroimatta`.
- Meetings: `litteroi-cli status` lists each meeting as `litteroimatta`, `litteroitu` or `valmis`,
  the one being recorded as `nauhoitetaan (ääni)` or `nauhoitetaan (ääni ja video)`, then its folder,
  the recording's length while its audio is kept, such as `9 s` or `40 min`, and the meeting's name
  from `nimi.txt` when it has one, and `litteroi-cli transcribe-pending`
  transcribes the `litteroimatta` ones, skipping the newest while the app is recording it. Both
  transcribe commands also read the names on the screen videos into `nimet-ruudulla.txt`, and
  `litteroi-cli names <meeting folder>` reads them again. They then read whose tile Google Meet
  showed as speaking while each speaker label's words were said, by the tile's level meter or
  with no meter by its outline, into `puhujat-ruudulla.txt`, and
  `litteroi-cli speakers <meeting folder>` reads that again for a transcribed meeting. A screen
  video that does not open, as one a crash cut off in its first seconds, is left out with a
  warning, by `page` too.
  `litteroi-cli words <meeting folder>`
  adds word times to a `transcript.json` from before they were kept, by transcribing the meeting
  again without changing its text. `litteroi-cli retime <meeting folder>` puts a call recorded
  before 7.12.2026, whose call track started late and ran short of the mic, back in time: it pads
  the call track's start and moves the call's lines in the transcript, `korjattu.md` and the times
  `muistio.md` and `kysymykset.md` cite, unless the tracks show the loss lay elsewhere
  (docs/design.md). A call track 1 s or more longer than the mic, as the recorder of 7.12.2026
  could leave after a device change, gets its excess cut out of the recorder's padding where the
  cut puts the user's words least over the call's, and the call's lines after it move as much
  earlier. `litteroi-cli page <meeting folder>`
  writes the meeting's `palaveri.html`, whose timestamps play the meeting in Firefox and whose form
  copies the answers to `kysymykset.md` as a prompt, then `vastattavat.html` beside the meeting
  folders with the questions of every meeting that has a `kysymykset.md`, and prints both
  `file://` addresses. `litteroi-cli
  export <meeting folder> <folder>` writes a finished meeting's minutes and corrected transcript as
  `<meeting>.md` into the folder, which the skill points at the meeting's Claude Code project.
  `litteroi-cli pdf <meeting folder> <folder>` writes its corrected transcript as an A4 PDF to
  share, `--minutes` with the minutes, with each frame `kuvat.txt` lists, as `[00:17:20]
  0.09,0.14,0.55,0.72 Caption`, cut from the screen video under the line said at its time.
  `litteroi-cli shot <meeting folder> <hh:mm:ss[@left,top,width,height]>...` saves those frames
  into the meeting's `kuvat/` for the skill to look at first.
- Skill: it runs `~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli`, and docs/usage.md says
  how to link it into `~/.claude/skills`.
- Update: `src/scripts/update.sh`, which the skill runs first, pulls main and installs the newest
  `litteroi-` release with `gh` when its build is above the installed app's `CFBundleVersion`,
  after Gatekeeper and the team ID check out. It skips a checkout on another branch or with local
  changes, so in a working checkout build and install by hand.
- Models download on first run into `~/Library/Application Support/Litteroi/models`
  (Whisper large-v3 about 3.1 GB, SpeakerKit models about 33 MB).
- Test audio lives outside the repo in `~/Downloads/litteroi-test-audio/results/`, a folder per
  comparison holding its clips and results.

## Rules

- Keep `openai_whisper-large-v3`. Turbo, Parakeet v3 and Qwen3-ASR made more errors on Finnish in
  the GAIK benchmark (github.com/GAIK-project/finnish-asr). So did Chrome's speech recognition and
  GAIK's Finnish dialect fine-tune on 50 FLEURS Finnish sentences, and Nemotron 3.5 ASR by its
  model card (docs/design.md). Each
  window of speech is transcribed in Finnish or English, whichever Whisper hears in it, so a
  meeting may switch between the two.
  Whisper names a window's language from how it starts, so windows are cut at speaker turns.
- Audio and screen videos never leave the Mac, and the app and `litteroi-cli` call no cloud API.
  Text reaches Claude only through the skill: a meeting's transcript, names included, the names
  `litteroi-cli` reads from the screen videos on the Mac, which of those names' tiles the call
  showed as speaking, and the glossary. No session opens the audio or the screen videos, and a
  new reading of them is worked out from numbers `litteroi-cli` prints, never from a frame.
- Models, recordings and transcripts never go under `~/Documents`, which iCloud may sync.
  WhisperKit defaults to `~/Documents/huggingface`, so always pass `downloadBase`.
- User-facing text is written in Finnish, and every string gets its English in the target's
  String Catalog (`Localizable.xcstrings`, `InfoPlist.xcstrings`); macOS picks one by the user's
  language order. Speaker labels follow the meeting's language. Code and identifiers are English.
- Code, the skill included, is `AGPL-3.0-or-later` (`LICENSE`); the README, `docs/` and the
  pictures are `CC-BY-SA-4.0` (`LICENSE-PROSE`). `Sources/CSpeexDSP` keeps SpeexDSP's BSD licence
  in its `COPYING`.
