<p align="center">
  <img src="src/assets/banner.svg" alt="Litteroi: a video call on a laptop, its sound as a waveform, and the transcript with a colour per speaker" width="100%">
</p>

Litteroi turns Finnish and English meetings into text on your own Mac, with nothing sent to the
cloud. `Litteroi.app` records every call with its screens, `litteroi-cli` inside it transcribes
with Whisper large-v3 and labels the speakers, and the `litteroi` skill has Claude Code ask you who
spoke and write the corrected transcript and the minutes. [src/docs/usage.md](src/docs/usage.md)
shows how to use each part.

Litteroi tells no one in the call that it records, so tell them: some countries require everyone's
consent to record a call.

On a Mac with Apple silicon and macOS 14.2 or later, paste this into Claude Code:

```text
clone TaitoUnited/litteroi with gh into ~/Projects/litteroi unless it is there already, then read its src/CLAUDE.md, run src/scripts/update.sh to install the app to ~/Applications so i can open it with cmd space litteroi, then install the litteroi skill
```

Code, the skill included: `AGPL-3.0-or-later` ([LICENSE](LICENSE)). This README, the docs and the
pictures: `CC-BY-SA-4.0` ([LICENSE-PROSE](LICENSE-PROSE)). SpeexDSP's echo canceller keeps its BSD
licence ([COPYING](src/Sources/CSpeexDSP/COPYING)).
