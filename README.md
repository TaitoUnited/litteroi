<p align="center">
  <img src="src/assets/banner.svg" alt="Litteroi: a video call on a laptop, its sound as a waveform, and the transcript with a colour per speaker" width="100%">
</p>

Litteroi turns Finnish and English meetings into text on your own Mac. Nothing is sent to the cloud.

- `Litteroi.app`: open it with Cmd+Space "litteroi" and it starts recording your mic, the call
  audio and every screen into `~/Litteroi/<date-time>/`, with a small window you can close. From
  the install on, a watcher runs all the time. Its menu bar icon shows only while meetings wait for
  `litteroi` in Claude Code, and Control-Option-H hides or shows it. Every call, in a call app or a
  browser, is recorded with every screen from its first seconds and stops when the call ends, with
  no question. Control-Option-T starts or stops a recording from any app, with no window or Dock
  icon, so it also ends a call's recording you do not want kept, Control-Option-V records every
  screen too and Control-Option-A only the audio, from the start or midway, and a recording started
  during a call stops when the call ends. When the screens were recorded, the names on the call's
  tiles are read from them on the Mac to help tell who spoke. Keep the menu bar's Mic Mode for
  Litteroi on Standard: Voice Isolation filters the recording, and the window opens to say so.
- `LitteroiCore`: Whisper large-v3 in Finnish or English (WhisperKit) and speaker labels
  (SpeakerKit, pyannote community-1).
- `litteroi-cli`, inside the app: transcribes a mic recording, optionally with a separate call
  recording, into `transcript.md` and `transcript.json`. On speakers, it first removes the call's
  echo from the mic. The watcher deletes a meeting's audio 14 days after its minutes are written.
  While a meeting is being recorded, `litteroi-cli live` writes what is said into the meeting's
  `live.md`, about half a minute behind and without speakers, so you or Claude can follow it or
  write minutes during it. The full transcription with speakers runs afterwards as before.
- The `litteroi` skill for Claude Code: type litteroi in any session and Litteroi updates itself
  from this repository's releases, Whisper transcribes the new recordings, then Claude asks you who
  each speaker is, fixes the transcript and writes `muistio.md`. Each meeting gets a page,
  `palaveri.html`, to open in Firefox: the questions, which you answer on the page and paste back as
  the prompt its button copies, the minutes and the whole transcript, where a click on a timestamp
  plays the meeting from there. The questions of every meeting that waits for answers are also on
  one page, `~/Litteroi/vastattavat.html`, whose button copies one prompt for them all. The names
  and terms you confirm go into `~/Litteroi/sanasto.txt`, so the next meetings start from them. The finished meeting is also copied as one Markdown file to the
  Claude Code project it belongs to, for later sessions there, and the transcript is written as a
  PDF in `~/Downloads/litteroi/` with a Slack draft to share it. Each meeting is named from your
  calendar, or Claude asks you. Claude reads the transcript and the names on the screen; the audio
  and the screen videos never leave the Mac.
- `src/scripts/release.sh` publishes the app, signed and notarized, as a GitHub release that the
  skill installs; see [src/docs/design.md](src/docs/design.md).

Requires macOS 14.2 or later on Apple silicon and the GitHub CLI `gh`, signed in to an account
that can read this repository. Building it needs Xcode and XcodeGen. The first transcription
downloads about 3.1 GB of models.

Litteroi tells no one else in the call that it records, and every call is recorded from its
first seconds. Tell the others when the call starts, and share the transcript only where
they are fine with it: some countries require everyone's consent to record a call.

## Getting started

Paste this into Claude Code:

```text
clone TaitoUnited/litteroi with gh into ~/Projects/litteroi unless it is there already, then read its src/CLAUDE.md, run src/scripts/update.sh to install the app to ~/Applications so i can open it with cmd space litteroi, then install the litteroi skill
```

## License

The code, the `litteroi` skill included, is free software: you can redistribute it and/or modify
it under the terms of the GNU Affero General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later version. See
[LICENSE](LICENSE). SpeexDSP's echo canceller in `src/Sources/CSpeexDSP/` keeps its BSD licence,
in [COPYING](src/Sources/CSpeexDSP/COPYING).

This README, the docs in `src/docs/`, the banner, the social preview and the app icon are licensed
under the Creative Commons Attribution-ShareAlike 4.0 International License. See
[LICENSE-PROSE](LICENSE-PROSE).
