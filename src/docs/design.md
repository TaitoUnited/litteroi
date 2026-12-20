# Design decisions

## Recording app

- A Mac app named Litteroi, so Spotlight finds it with "litteroi".
- Opening it starts recording. Opened with Cmd+Space, it shows the small window (timer,
  mic and call levels, Lopeta ja tallenna) and a Dock icon. Started by the watcher, for a
  call or from Control-Option-T, V or A, it shows neither, so the meeting stays in front, as the
  user asked: the app is an `LSUIElement` that takes the regular activation policy only while its
  window is open. The window opens anyway when a recorder fails, when the Mic Mode is not
  Standard, when the watcher is not running, and when Litteroi is opened again from Spotlight or
  the watcher's Näytä nauhoitus.
- Control-Option-T, Cmd+Q or the button saves the tracks and quits; closing the window leaves the
  recording going. A recording under 2 s is deleted. The app only records: Whisper runs when the
  user types litteroi in Claude Code, so the machine is busy only when they choose.
- Audio is written while recording, so a crash still leaves a usable file.
- Two tracks: the mic (AVAudioEngine) and everything the Mac plays except Litteroi itself,
  through a Core Audio process tap (macOS 14.2+, `NSAudioCaptureUsageDescription`, "system audio
  recording" permission). A tap on call apps alone would miss a browser call whose audio process
  starts after the recording. A call track with under 10 s of sound is dropped as no call.
- The call track writes each cycle of the tap where its host time falls on the mic track's clock,
  with silence for a gap, as the mic track does. Until 7.12.2026 it wrote the cycles one after
  another: it started when the tap's first cycle came, after the mic, and lost the cycles skipped
  while a device changed format. Of nine calls with both tracks still on the Mac that day, the call
  track was 0.04 s to 3.2 s shorter than the mic in six, 0.09 s longer in one, 10.9 s shorter on
  7.12. and 30.9 s on 19.11., and its words came seconds early beside the mic's: in the 3.12. call
  whose call track was 3.2 s short, the user's "Eihän silleen. Joo." fell in the middle of the
  sentence it answered, and the user wrote "wtf äänet ei kyl oo nyt oikeessa järkässä tässä".
- `litteroi-cli retime` puts such a call back in time: it pads the call track's start with the
  silence it lost and moves the call's lines by as much, in the transcript, `korjattu.md` and the
  times `muistio.md` and `kysymykset.md` cite. Both tracks stopped together, so the loss lies at
  the start: the user's words overlapped the call's least with the call moved 3.4 s on 3.12.,
  4.0 s on 30.11. and 28.3 s on 19.11., against shortfalls of 3.2 s, 3.2 s and 30.9 s. A loss
  later in the call would move only part of it, so the command leaves the meeting alone when the
  move puts the user's words more over the call's, or when the tracks' levels, compared as for the
  room on the call below, put the call ahead of the mic by more than 2 s under its shortfall or
  1.5 s over it. A shortfall under 1 s is left as within the new recorder's gaps, and one over
  10 s and a tenth of the recording as a track at the wrong rate. A time `muistio.md` cites where
  both a moved line and an unmoved one start stays and is named. On 7.12.2026 it moved the lines
  of the calls of 19.11. at 10:01, 30.11. at 13:57 and 3.12. at 15:00, and padded the call tracks
  of the room meetings of 30.11. and 7.12., whose transcripts are of the mic. The PDFs shared
  before that keep the old times.
- The recorder of 7.12.2026 could run a call track long instead. In the 15:35 call that day the
  devices changed 11 s in and the mic gave nothing for 1.4 s, but the call track got 17.8 s of
  silence there and ran 16.4 s longer than the mic, so the first cycles after the change must
  have come stamped 16.4 s ahead of the clock. Every line of the call after the gap came late,
  and the user heard the voices out of step. The recorder now takes no host time past the clock
  and logs the first that lies ahead. `litteroi-cli retime` takes the excess of a call track
  1 s or more longer than the mic out of a run of exact zeros at least as long with sound after it,
  the recorder's padding, where the cut puts the user's words least over the call's, and moves
  the call's lines after it as much earlier. It refuses when no such run exists or no cut lessens
  the overlap. In that call the overlap fell from 34.7 s to 11.3 s, a question of the call moved
  into the 9 s pause of the user's that it had filled, and the user's thanks came right after the
  call's promise they answered.
- The call track is read at the aggregate device's sample rate, not the rate the tap reports.
  AirPods in their call profile run at 24 kHz while the tap reports 48 kHz, so Signal calls
  recorded before 10.11.2026 play at double speed. `litteroi-cli transcribe` warns when a call
  track's length differs from its mic track's by over 10 s and over 10 %.
- When the screens are recorded, every display is, one video each, so what was shown in a meeting
  can be looked up later: ScreenCaptureKit, H.265, up to 10 frames a second and at most 1920 points
  wide. ScreenCaptureKit sends a frame only when the screen changes, so a slide left up costs next
  to nothing, and the last frame lasts until the recording stops. It needs the screen recording
  permission, which the first recording asks for; without it the audio is still recorded and the
  window says why the screens are not.
  Until 7.12.2026 it was 2 frames a second, which timed a tile's level meter to half a second, and
  the user wrote "the screen recording is still pretty bad framerate and i think its doing you ill
  effects. should we up that?". A 41-minute call took 108 MB at 2 frames a second.
- A recording takes the screens too, every display, also while an external display is connected,
  as the user asked on 19.11.2026: "next time capture always screen even though im on second
  monitor as well". This reverses the rule of 9.11.2026, under which a recording took only the
  audio while an external display was connected, and the AI Coffee of 18.11.2026 was recorded with
  no screen video. This holds for every start that names no mode: a call recorded on its own, Control-Option-T, the menu and Spotlight.
  Control-Option-V records the screens too and Control-Option-A only the audio, from the start or
  midway. macOS shows a purple item in the menu bar for
  as long as an app captures the screen, and no app can hide it. The user asked for both keys and
  for the switch midway. The watcher opens the app with `--video`, or switches a recording
  going on with a distributed notification, and each stretch of screen recording is its own
  video, `screen-<display>-<second>.mov`, named by the second of the meeting it starts at, which
  the page uses to show it only while it was recorded. The app writes `ääni` or `ääni ja video` to
  `.nauhoitus` in the meeting folder while it records, so `litteroi-cli status` and the watcher's
  menu say which. The call track needs no switch: its purple dot shares the menu bar's one privacy
  dot with the call app's microphone and camera, which take it during a call.
- On speakers, the mic also picks up the other participants. Before Whisper, `litteroi-cli`
  removes that echo with the call track as the reference: GCC-PHAT finds the delay between the
  two tracks every 30 s, since the recorders start apart and their clocks drift, then SpeexDSP's
  echo canceller (vendored, BSD) subtracts the call from the mic. A line of the user's whose words
  mostly repeat a call line at the same time is dropped as leftover echo. With headphones no
  delay stands out and the mic track is used as recorded. `mic.caf` itself is never changed.
- The call track is cut where its speaker changes, so a call with one other person was one line
  from their first turn to their last, and every line of the user's sorted after its start and
  merged into one line too: the briefing of 24.11.2026, one colleague in Meet, came out as 8
  lines, two of them 13 minutes long, and the echo check, which held each line of the user's
  against all 13 minutes, dropped four of them. A line of either track is now cut at the first
  sentence end after a line of the other track starts inside it, before the echo check. Transcribed
  again, that meeting came out as 97 lines in the order they were said, with those four back.
- Apple's voice processing on the mic would cancel echo while recording, but it is not known to
  cancel what other apps play, may turn their sound down during the call, and would change the
  recording for good.
- While a call app runs voice processing on the built-in mic, macOS hands the mic to other apps
  as 3 channels with a discrete layout, which a test on 17.11.2026 showed to carry the same room
  sound at about the same level. AVAudioConverter's downmix turns that layout into silence without
  an error, which left the mic track of that day's daily empty, so `TrackWriter` takes the mean of
  a buffer's channels itself before converting it to 16 kHz.
- macOS filters the mic of any app, one with no voice processing too, whose Mic Mode in the menu
  bar is Voice Isolation, which Apple describes as isolating the voice and attenuating other
  signals. That changes `mic.caf` for good, may turn down the people further from the Mac in a
  room and hands the echo canceller a filtered track. The mode is the user's pick per app and no
  app can set its own, so while Litteroi's is not Standard the window opens and says so. Apple
  does not say whether `activeMicrophoneMode` or `preferredMicrophoneMode` follows the menu for
  such an app, so the app reads both and logs them.
- In-person meetings use the mic track alone, split by speaker.
- So does a meeting held in one room while a call runs on the Mac. On 23.11.2026 three people sat
  around the user's MacBook with a colleague's laptop in the Meet call, the call track held sound
  for 41 s of 1153 s, and the transcript put the whole room under the user's name, 16 minutes of
  it as one line. In every call `litteroi-cli` tells the mic's speakers apart, and when two or more
  of them speak for 30 s or more each while the call is silent, it transcribes the mic track as
  recorded, split by speaker, and leaves the call track and the echo canceller out. What the call
  played is then in the transcript as the mic heard it from the speakers, and not at all with
  headphones. Of the 20 meetings with both tracks on that day, the call held sound for 4 % of that
  recording and for 18 % to 59 % of the others. One voice beside a quiet call, as when the user
  presents, stays a call with the mic under the user's name.
- A room meeting can have a call that talks for longer. On 7.12.2026 a colleague sat beside the
  user, muted in the Meet call, so the colleague's voice reached the call through the user's mic
  alone. The call track held sound for 57 s of 554 s, 10 %, and the transcript put the colleague's
  lines under the user's name. When the call track holds sound for a tenth of the recording or
  more, the mic is taken as a room only when the nearest of its voices is 3 dB or more above every
  other: the room meetings of 23.11., 30.11. and 7.12.2026 had 5 to 7 dB, and none of the five
  calls with both tracks still on the Mac that day whose call track held sound for 49 % to 62 %
  had two voices while the call was silent. The user's own voice split in two by the speaker model would be two voices at about
  one level, which the 3 dB keep a call. The extra pass of the speaker model over the mic took 27 s
  for five of those meetings together, its model's load included.
- In a room meeting the user's first name goes to the voice whose median level on the mic is 6 dB
  or more above every other voice's, since the user sits at the Mac: on 23.11.2026 the user's was
  8 dB above the two others'. That is one meeting, so the transcript says under its title, and in
  `room` of `transcript.json`, that it is a room meeting and how the name was given, and the skill
  asks the user about that label like any other. With no voice that far above the rest, every
  label is Puhuja and a number. Telling the user's voice from a profile kept across meetings would
  be biometric data, as under Privacy.
- Transcribed again on 23.11.2026, that meeting came out as 109 lines: 41 under the user's name,
  the voice the minutes had named as the user's, 36 and 29 under the two colleagues' labels, 2
  under a fourth label and 1 unknown. The numbers of this and of the page's audio were kept in
  `~/Downloads/litteroi-test-audio/results/room-23-nov/`, which was gone by 2026-12-04.
- A room can also be on the call through another device, such as a speakerphone on a colleague's
  computer, while the user's Mac is in the same call. The call track then holds the room after the
  network delay, and the far end, and the mic holds the room a second time and the far end as the
  room's speaker played it. The check-in of 3.12.2026, 7 minutes recorded that way, came out as 73
  lines, 31 of them the mic's under the user's name, among them garbled copies of what a call
  speaker's line said a second later. The user chose that such a meeting is transcribed from the
  call track alone, with the mic left out: "a, call sound only", on 6.12.2026.
- The Mac cannot see a device on another computer, so `litteroi-cli` looks for the room coming
  back. It compares the two tracks' levels, 20 ms at a time, in blocks of 30 s: a block returns the
  room when its levels correlate best, and by 0.4 or more, with the call 0.1 s to 2 s after the
  mic. A call app never returns a voice to the Mac it came from, so at a desk the tracks share only
  what the Mac's speakers played, the mic after the call, and with headphones nothing. On 3.12.2026
  7 of the 13 blocks returned the room, by 0.40 to 0.84 and 0.34 s to 0.5 s late, and 4 held what
  the call played, the mic about 0.22 s after it. Of the 299 blocks of the four other calls whose
  audio was on the Mac on 6.12.2026, none correlated by more than 0.28 that way. The mic is left
  out when a fifth of the blocks return the room, two at least, and the call holds sound for 70 %
  of the mic's speech, its 100 ms within 15 dB of its loudest: 88 % on 3.12.2026, and 15 % to 18 %
  in the three other calls where the user spoke, whose own voice is on the mic alone. In mixes of
  those tracks, that second test kept the mic for a colleague at the next desk in the same call and
  for a room whose device was muted for half of the meeting. The transcript then says
  `Huone puhelussa` under its title, and in `roomOnCall` of `transcript.json`, with those figures.
  Every label is a voice on the call track and none carries the user's name.
- A speakerphone plugged into the user's own Mac is the Mac's microphone: the call track holds none
  of the room, no block returns it, and the meeting stays a call with the mic under the user's
  name. What is said in the room before the other device joins, or while it is muted, is on the mic
  alone and goes with it. One recording is all the evidence. A call on the Mac's speakers was
  tested only as mixes of other meetings' tracks, in which no block returned the room. With the
  mic track cut 0.3 s short at its start in such a mix, the echo read as the room, and the second
  test kept the mic where the user spoke; the app starts the mic before the call track, which
  puts an echo later still. A far end whose speakers send the user's voice back through a whole
  call, 20 dB down in a mix, read as the room, and a call track that started 0.4 s late against
  the mic put the room of 3.12.2026 on the echo's side, where the mic stays in. The figures were
  kept in `~/Downloads/litteroi-test-audio/results/room-on-call/`, which was gone by 2026-12-09.

## Finishing with Claude

- Claude takes text, images and PDFs but no audio, so Whisper still transcribes on the Mac and
  Claude works from its text. The `litteroi` skill rewrites each line into what the speaker
  most likely said, from context and from `~/Litteroi/sanasto.txt`, so that `korjattu.md` reads
  as understandable Finnish, with `[?]` after a guess and `[epäselvä]` where nothing makes
  sense; `transcript.md` keeps Whisper's words. Fixing only the words whose right form was clear
  left whole lines unreadable, and the user asked for understandable Finnish. A line with nothing
  meaningful in it is left out, and a line whose speaker cannot be told is labelled Epäselvä, as
  the user asked. It then writes the minutes: summary, decisions, tasks and unclear passages.
- The skill writes `korjattu.md` before it asks who spoke, so the questions and the page quote
  lines the user can read.
- Each meeting has a name in `nimi.txt`, shown on its page, by `litteroi-cli status` and in the
  project's copy. The skill takes it from the user's calendar event at the recording's start, or
  from the transcript and asks the user, since the user could not tell which call a page was
  for.
- When the screens were recorded, `litteroi-cli` reads the names the call app shows on the
  participants' tiles into `nimet-ruudulla.txt`, so the skill can guess the speakers from who was
  in the call. It reads a frame every 10 s with macOS's own text recognition (Vision, Finnish and
  English) on the Mac and keeps only lines shaped like a name, outside the menu bar and away from
  a list of the call apps' and browsers' labels, that stay on screen for 2 minutes or more in at
  least a third of the frames. A one-letter misreading counts with the name. Since the screen does
  not show the call the whole time, a name in another window, such as a document, can pass these
  checks too, so the skill asks the user about no name on the screen alone, as the user said on
  20.11.2026. No face recognition:
  a model that recognises faces across meetings would be biometric data like voice profiles.
- From the same videos `litteroi-cli` reads whose tile Google Meet showed as speaking, into
  `puhujat-ruudulla.txt`, since the user asked on 17.11.2026: "what you dont check from video
  when someone speaks so you could more easily map participants". Meet draws a thin line around
  the tile its sound comes from: #b4ccfb around a tile that shows a camera, and a light tint of
  the tile's own colour around one that shows a picture, #feb9ca around a dark red one. The tool
  looks in every frame for a thin top and bottom line of one light tint over the same columns, at
  least 100 pixels wide and 50 apart, and reads the name in the tile's bottom left corner with
  Vision. It does not look for the sides, which the video does not keep where a tile shows a
  camera. A box filled with the tint, such as a highlighted cell of a spreadsheet someone shares,
  is no outline, and an outlined tile with no name to read is left out. Finding the lines took 6 s
  for a 24-minute video and reading the name in each frame 135 s more, so a name is read again
  only when the white pixels where it stood change, which brought the whole to 5 s.
- The recorder wrote a frame whenever the screen changed, up to 2 a second until 7.12.2026, and
  the outline coming and going is such a change, so an outline was timed to half a second. It
  follows the sound: taken as 0, 0.5, 1, 1.5 and 2 s late, the first version of the reading named
  another person than the minutes on 20, 15, 11, 13 and 17 lines, so the tool takes it as 1 s
  late. Checked again on
  4.12.2026 on the four Meet calls whose videos were still on the Mac, two of them held in one room:
  the share of speech whose tile was outlined that much later moved by at most 6 points between 0.5
  and 2.5 s in each, so 1 s stays. The outline started a median of 1.8 s after a voice did over 48
  starts of the 24.11. call and 3.2 s over 11 of the 3.12. one, up to 6 s, and ended a median of
  2.3 s after it, while the level meter in a tile's corner moved with the voice. So no delay times a
  short line said between two voices from the outline.
- Since 4.12.2026 the tool times a tile by that level meter, since the user said on 3.12.2026, about
  a question that named the outlined tile for a short line: "what. eikä kehystänyt. yhdistä
  tarkemmin äänen ja visuaalin ajoitus". Meet draws a disc of #b0c5f2 in a tile's top right corner,
  about half its width below the tile's top line: 26 or 27 px across on this screen and 16 to 20 px
  in the small copy of the call inside a screen someone shares. Three marks of #102662 in it are
  dots 4 px high while the tile is quiet and bars of 8 px or more while it sends sound, and the disc
  goes away once the tile has been quiet for a while. The tool looks in every frame for a round area
  of one light tint, 16 to 44 px across, with darker marks in its middle, and takes it as sound when
  the marks are higher than a quarter of its width. The user's own tile has no meter, since Meet
  shows the own microphone's level in the bar under the tiles.
- A meter belongs to a tile the call has outlined, in that frame or an earlier one of the video,
  whose top right corner it sits in, and the name is read in that tile's corner in the meter's own
  frame. So a tile is read only once Meet has outlined it. Looking for the tile's edges around the
  meter was tried first and dropped: in the 24.11. call it gave the meter of the small copy of the
  call inside a shared screen the name of the tile beside it, and the meters then named the right
  tile for 57 % of their seconds, against 99 % from outlined tiles. Only an outline with a name to
  read counts as a tile, and not one that lies inside another of the same frame: in the 30.11. call
  a light box in a camera picture took its tile's place, and in a line that the tile's outline
  covered for 21 s its meter had a name for 3 s.
- A tile with a meter counts while its bars show, taken as 0.25 s late: up to half a second passed
  between two frames at 2 a second, and 0.25 s and 0.5 s scored within a point of each other. Its
  outline is left out when its meter showed sound during the outline or in the 7 s before it. A
  tile with no meter, as the user's own, counts by its outline, 1 s late as before. The bars show
  for about half of the
  time a voice speaks, so a tile is shown for less of the speech than its outline was.
- The change was measured on those four calls as the delay was checked on 4.12.2026: the tool ran
  on copies whose transcript held one line per quarter second in which the voices of one tile
  spoke, 2,489 s in all, with the build of 3.12.2026 and with this one. Seconds a tile was shown
  for, on the speaker's tile and on another:

  | Speech | Outline alone | With the meter |
  |---|---|---|
  | All 2,489 s | 855 s and 27 s, 97.0 % right | 623 s and 17 s, 97.3 % right |
  | The 193 s within 3 s of a change of speaker | 107 s and 27 s, 79.9 % right | 70 s and 13 s, 83.9 % right |
  | The 83 s in turns of under 4 s | 38 s and 20 s, 66.0 % right | 29 s and 5 s, 84.5 % right |

  The line of 3.12.2026 at 00:00:44 that the user's words were about had the tile outlined after
  it at 75 % before, and now has at 85 % the tile the video shows outlined until 00:00:47. Of the
  17 s still on another tile, about 7 are on the user's own tile, whose outline lags as before,
  and the rest on a tile whose meter showed sound while another voice spoke. The reading took 2 to
  10 s for each call, against 1 to 7 s before.
- For each speaker label, and for each line of the transcript, the file gives the seconds of its
  words, the seconds of those in which a tile showed sound, by its meter or with no meter by its
  outline, and each name's share of them. The Mac never plays the user's own microphone, so the
  user's tile is outlined while they talk over a label of the call track, never as that label's
  voice, and is left out for those labels.
- The reading was checked on 17.11.2026 against the names in `korjattu.md` of the 13 finished
  meetings that still had their screen videos. Seven were Meet calls. Of their lines with an
  outline, the top name was the line's speaker on 125 of 139, and on 73 of 76 with 5 s or more of
  outline; of their labels on 21 of 24, and on 15 of 15 with 10 s or more of outline and one name
  at 70 % or more. The misses are short lines said while someone else talks, where the outline
  stays on the one talking, and one label of the 9.11. interview whose 9 s all showed another
  participant's tile. The 17.11. daily had 35 s of outline in 14 minutes, as other windows were in
  front of Meet for the rest: the file knows only the time the tiles were on screen.
- The other six had no outline to read. Four were Signal calls, in which the tool found no such
  outline. The 16.11. Manager call ran in Firefox with small tiles outlined in a darker #888cdc,
  likely Teams. Its tiles cut the names short, and on the four lines where a name could be read
  it was not the speaker the minutes name, so that colour is left out until Teams is looked at on
  its own. The sixth had 10 s of video.
- The skill still asks about every label and gives the tile's share as its guess, which the
  user chose on 17.11.2026 over naming a label unasked once its tile is sure. The outline shows
  whose microphone carried the sound, so when the user sits muted beside a colleague, their own
  voice gets that colleague's tile, and only the user can tell that from the quoted lines.
- In a room meeting the outline is no evidence of who spoke. On 23.11.2026 the one laptop in the
  call heard the whole room, so Meet outlined its owner's tile for every voice, 100 % of the
  outlined seconds of each label. The file is still written, since a tile of someone outside the
  room would name a voice the mic heard from the speakers.
- No session opened a frame for the outline. The colours and positions came from numbers a
  throwaway tool printed: runs of one colour, the boxes of name-shaped lines and the colours at
  given points. For the meter the session of 4.12.2026 opened four pictures cut from frames of the
  30.11., 24.11. and 3.12. calls, which went to Anthropic, against the rule in `CLAUDE.md` that a
  new reading is worked out from numbers alone. The rest came from numbers, as before.
- Before writing, the skill asks the user who each speaker is, quoting the lines around a few of
  each speaker's lines with its own guess from how people address each other. A file of names
  written ahead of each meeting was too much work, and the user knows the voices. The user asked
  for the context around each line and for a way to hear it with a click, and to answer on the
  page rather than in the chat.
- `litteroi-cli page` writes each meeting's `palaveri.html`, with the questions, the minutes and the
  whole transcript, and every timestamp on it plays the meeting from there, showing the screens as
  they were. The user opens it in Firefox, since Preview plays neither the CAF tracks nor a jump to
  a time. The tool mixes the tracks into `palaveri.m4a` (AAC) and copies each screen video as H.264
  `screen-<n>-<second>.mp4`, since Firefox may not play the recorder's HEVC; no session opens the
  audio, the tool does the copying. The mix raises a faint mic: in the room meeting of 23.11.2026
  the mic's speech sat at -58 to -68 dB on the page, against about -21 dB in earlier meetings, and
  the user heard nothing. The tool takes the level of the mic track during the words the
  transcript has from it, over the 3 s before and after each tenth of a second, and raises the
  track there so that those words reach -22 dB, by 40 dB at most and never down, after a high-pass
  at 80 Hz, which brought the three speakers' words to -22 to -26 dB and 104 of the 109 lines to
  -35 dB or more. A stretch with no such words within a second is mixed as recorded, so the call's
  echo on the mic is not raised between the user's lines, and so is a mic that is loud enough. The
  mix is held under 0.95 of full scale by a limiter that looks 10 ms ahead. The gain follows the
  transcript and not the level alone, because the level cannot tell the call's echo on the mic
  from speech. Words under 12 dB above the track's hiss, its quietest tenth, set no gain and take
  the lower of the gains around them, since Whisper makes up lines in a silence: in the meeting of
  16.11.2026 at 15:00, 11 of the user's 16 lines sat at the hiss's level. AVFoundation's own mix,
  used until then, has a volume per track but nothing that follows the speech. Where both tracks
  hold the room, the page plays one, the track the transcript came from, since the two together
  play each voice twice about a second apart: the mic in a room meeting, whose call tracks of
  30.11. and 7.12.2026 held the room again 1 s after it, by correlations up to 0.84, through
  another device in the room, and the call where the room was on the call, which the tool checks
  again in a transcript from before 6.12.2026, as that of the 3.12. check-in. Each question has
  a field for its answer, with none for
  glossary terms or other notes since the user asked them gone, and a button copies the answers as a prompt for the skill,
  numbered as the questions are. The page keeps them in Firefox's local storage meanwhile.
  The same button stands in the header beside the count of answers and copies the answers given
  so far, since on 7.12.2026 the one page held 106 questions with the button under the last of
  them, and the user, having answered 12, asked: "litteroi html should have option to copypaste
  in progress answers". It leaves the page where it is unless the copy fails, when the prompt
  shows under the last question to copy by hand.
- The page keeps the cursor in an answer from the first question to the last, since answering five
  meetings' questions with the mouse was slow and the user said on 12.11.2026 that they are always
  in the field. `Enter` ends an answer, pauses the meeting and puts the cursor in the next
  question's field; in an empty answer it takes the question's guess, since the user had left such
  answers blank and the prompt called them open; from the last answer it copies the answers as the
  button does. It wrote `kyllä` into the field until the user asked on 16.11.2026 that it put the
  answer only into the prompt: the field stays empty and shows `kyllä` greyed out in place of its
  hint, and local storage keeps that mark. `Shift+Enter` moves back to the previous question's
  field, also asked on 16.11.2026. A click on a timestamp inside a question plays it and
  hands the cursor back to that question's answer. `Ctrl+P` plays and pauses from inside a field,
  and `Ctrl+L` plays the line the question asks about, the quoted line whose speaker the question's
  own line names in bold. `Ctrl+N`, which played the question's next quoted line, went on
  16.11.2026 as the user asked. Firefox's own keys use Control only for `Ctrl+M` and the tab keys,
  and in a field the two replace macOS's cursor up and down a line, which the arrows still do. The
  selected question lists these keys and no others: the keys for outside a field, `j`, `k`, space,
  `l`, `n` and `c`, are gone with their hints, `Shift+Enter` makes no new line, and `Esc`
  still takes the cursor out but is not listed, all as the user asked on 12.11.2026.
- A quoted line under a question plays from its quoted part and stops a second and a half after it,
  half a second until 7.12.2026, which the user had picked over playing on. That day six clips of
  three meetings still ended too soon, "liian lyhyt klippi lopusta" three times and "liian
  lyhyt leike lopusta" once: Whisper's last word in a stretch ends early or drops the words after
  it, as "tää kyseinen" was heard again with "äänikäynti" after it. A line carries the time its
  utterance starts, and an utterance
  ran for minutes, so the quoted words came long after a click. Whisper already timed each word, so
  `transcript.json` keeps them per utterance, and the page matches each quoted part, in the
  corrected transcript's words, to the stretch of Whisper's words most like it. A quote that ends
  in punctuation plays to its last word, so the text the user reads along shows all the clip
  plays. One cut midway or ending in `[epäselvä]` runs on to where Whisper's punctuation ends the
  sentence of its last matched word, within five seconds, else to the last clause end within them,
  quoted last words Whisper heard otherwise add as many words, and an `[epäselvä]` that opens the
  quote reaches back to its clause's start, since a quote whose last words were corrected or cut
  midway stopped before what its question was about, three times in two rounds, and a clip that
  stopped at the comma after an unclear word left out the words it is made out from. A clip that
  played on past its quote's text was then too long to read along. The page keeps each answer under a hash of its question's words, since a new round
  numbered from 1 again had shown the last round's answers.
- Every clip stops. A quote none of whose parts Whisper heard alike, such as "Siis mä venaan"
  against "Herran katsomassa", played from its time with no end, on to the end of the meeting, so it
  plays the lines that start in its second or the one before, at most 10 s, and 8 s when there is no
  such line. A pause over 3 s between two of a clip's words ends it before the pause, since Whisper
  put "Huomenta." 16 s after the rest of its line, and when the words a mark such as `[?]` asks
  about come after such a pause, the clip starts after it instead: on 7.12.2026 two clips of the
  30.11 weekly stopped 5 s and 18 s before their asked words, and the user answered "leike loppui
  kesken kaiken" and "leike loppui taas". Asked words Whisper heard otherwise match nothing, so
  their place is where the parts matched around them leave a gap: the 3.12. weekly's "kampanjan
  alkamis- ja päättymisajat [?]", heard as "kampanja on ollut tässä päättymissä" 5 s after "Okei.",
  played "Niin just. Okei." and stopped, and the user answered "liian lyhyt äani lopusta" on
  7.12.2026. A clip under 6 s, such as a lone "Joo.", plays as
  much more on each side as makes it 6 s, since 1.5 s on each side was still "liian lyhyt leike".
  Each clause of a quote is matched on its own and one Whisper heard otherwise is passed over, since
  a quote whose second clause Whisper heard otherwise matched nothing and played its line's first 10
  s, where the asked words were not. The user answered "ihan mahdottoman liian pitka kohta", "liian
  pitka leike" and "liian lyhyt leike" to such clips on 5.12.2026. The header counts the answered
  questions, as "Vastattu 12 / 86", after the user asked the same day for "some sort of progress
  indicator here on how many things i still ahve to answer".
- Every `litteroi-cli page` run also writes `~/Litteroi/vastattavat.html`, the questions of every
  meeting that has a `kysymykset.md` on one page, oldest meeting first, each under its date and
  name with its own count beside the page's. The user wrote on 5.12.2026, in answers to one page,
  "litterointi should probable have just all litteroitiavat things in one html in thef uture",
  when three meetings waited with 2, 71 and 30 questions on three pages. Each meeting's clips play
  its own `palaveri.m4a` and move its own screen videos, `Enter` runs on into the next meeting,
  and one button copies one prompt holding each meeting's block as its own page copies it, one
  after another, so the skill reads it as before. Both pages run one script, a meeting's own page
  being a page of one meeting. Firefox keeps a `file:` page's local storage to that one file,
  since its origin is the file's whole path while `security.fileuri.strict_origin_policy` is on,
  as by default, so the two pages share no storage. The one page frames each meeting's own page,
  hidden, at `#vastattavat`, and that page hands over its answers with `postMessage` and stores the
  ones typed on the one page. Each side saves the time with its answers and the later save wins,
  so answers typed on either page show on both.
- A screen video starts at the meeting second its file is named for, with a black frame until
  ScreenCaptureKit's first frame comes, about three seconds later. Its movie used to start at that
  first frame, which put every frame about three seconds early against the audio. The black frame
  is written rather than left as an empty edit, since a browser may skip an empty edit. `litteroi-cli
  words` adds the times to an older transcript by transcribing it again, keeping its text. The page opens with the cursor in the first unanswered question's field, as the user
  asked, so the first answer needs no key; an address that names a transcript line opens on that
  line instead, with no field in focus.
- `litteroi-cli export` copies a finished meeting, its minutes and corrected transcript in one
  Markdown file, into `~/.claude/projects/<project>/meetings/` of the Claude Code project it
  belongs to, so later sessions there can read it; a note in that project's memory says where.
  The copy stays outside `memory/`, since a team repository's memory is shared with colleagues
  and a meeting is not. The skill picks the project from the meeting and asks when none fits.
- `litteroi-cli pdf` writes the corrected transcript as an A4 PDF to share, since Slack cuts a
  message at 40,000 characters, less than an hour of transcript. AppKit's text system lays it out in
  Helvetica Neue, so it needs no LibreOffice, whose headless run sees only its own fonts. Its name
  is the kind and short name of `lyhenne.txt` around the date, such as
  `daily-mon-9-nov-2026-sis-meks-transcription.pdf`, as the user asked, and the date and the
  meeting's whole name without the file. The skill then drafts the post's text as what each
  attendee should do, from the minutes' action items, which the user asked for on 20.11.2026 in
  place of a line of the meeting's topics. It goes where the project's memory says, or the skill
  asks once and writes the answer there. The PDF says the meeting was recorded, since Litteroi
  tells no one else in the call.
- The skill starts Whisper (`litteroi-cli transcribe-pending`) for every recorded meeting, in
  the background, and finishes the meetings already transcribed meanwhile. Whisper takes about
  20 minutes per hour of audio. A meeting the app is still recording is left for the next run.
- Claude cannot hear the audio, so it can point out that two speaker labels look like one person
  but cannot check it.

## Live text

- The user asked on 17.11.2026, while recording a meeting they took the minutes of, to read what
  was said while it still ran, to fill in the minutes during it: "on the go while recording still
  goes". `litteroi-cli live` writes the meeting's `live.md` while the app records,
  from `mic.caf` as the app writes it, since a CAF stays readable while it grows.
- It waits until 15 s of new audio is in, then ends a window in the middle of the quietest 0.4 s of
  its last 15 s, at most 30 s from its start, so no word is cut in two, and transcribes each window
  once. Whisper encodes 30 s on every pass however short the audio, so a text only seconds behind
  would encode the same audio again every few seconds, and its last words would change as more
  came in. A window costs one pass, as in the full transcription, and the text runs about half a
  minute behind.
- The lines carry their time and no speaker. SpeakerKit labels a speaker from the whole recording,
  so labels taken from the first minutes would change as the meeting goes on, and the user said of
  that meeting: "no need to take names this is a pöytäkirja". Each window takes the language
  Whisper hears in it, and one under 5 s, or in neither Finnish nor English, the language most of
  the meeting so far is in.
- It ends once `.nauhoitus` is gone or the app has quit, or when the track has not grown for 60 s,
  as after a crash, and transcribes the rest first. `live.md` is not `transcript.md`, so the meeting
  stays `litteroimatta` and the full transcription, with speakers and the call's echo removed, runs
  afterwards as before.
- It reads the mic track alone, so in a call it has the user's side and what the mic picks up from
  the speakers, not the call track.
- The app shows no live text and starts no live run. Asked on 17.11.2026 where the text should
  show once built into the app, in `live.md` or in an app window, the user answered "nowhere".
  Claude's reading: the command stays for when the user asks for it, and the skill runs it and
  reads `live.md`, as a session did that evening to fill in the minutes.
- On that meeting it ran from 58:20 to the end at 1:05:37 while the installed
  `litteroi-cli` transcribed the first 58 minutes at the same time. The two shared the Mac, and
  the 7.3 minutes of audio took 12.8 minutes, model loading included. The installed tool took 24.3
  minutes for its 59.5 minutes of audio, sharing the Mac with the live run for 13 of them.

## Meeting detection

- `LitteroiWatcher.app` is a helper with no Dock icon, inside the app bundle under
  `Contents/Library/LoginItems`. The app registers it as a launch agent
  (`SMAppService.agent`, `Contents/Library/LaunchAgents/fi.taitounited.litteroi.watcher.plist`)
  once, when `scripts/update.sh` installs it and runs `Litteroi --register-watcher`, which opens
  no window, or on its first launch, so turning it off in System Settings > General > Login
  Items & Extensions sticks. Registering only on the first launch would have kept the icon away
  until the first recording. `KeepAlive` has launchd start it again whenever it exits, after a
  crash or an update too; a login item would stay down until the next login.
- launchd keeps the signature of the app that registered the watcher. When the first release,
  signed with Developer ID, replaced a local build signed with a development certificate, launchd
  refused to start the watcher (`needs LWCR update`, exit 78) until it was registered again about
  10 s after the first try. So `--register-watcher` registers a watcher that is on again and
  retries until it runs, which takes about 18 s after such a switch and 3 s otherwise.
- Every 2 s it reads which processes use the mic (`kAudioHardwarePropertyProcessObjectList`,
  `kAudioProcessPropertyIsRunningInput`; no permission needed). Polling, because change
  listeners are reported unreliable.
- A call starts when a call app has held the mic for 3 polls and ends after 15 polls without one, so
  a short break in mic use does not end it. After 3 polls without one it is quiet: it may be over,
  or muted in an app that lets go of the mic. Browsers count as call apps, for Meet and Teams on the
  web, so dictation in a browser counts too.
- Its menu bar icon shows only while meetings wait for the `litteroi` skill, transcribed or not,
  leaving out the one Litteroi is recording: the user asked for the icon only when there is
  something to run in Claude Code. Beside it stands that number. The icon is a waveform, with a
  mic badge during a call and a record circle while Litteroi records. Its menu names that state
  and the count, says to type litteroi in Claude Code, and opens Litteroi or `~/Litteroi`. A
  recording alone does not bring the icon up: with no Dock icon either, macOS's orange mic dot is
  its only sign, which the user chose over an icon that shows with nothing to run.
  Control-Option-H hides the icon, or shows it with nothing waiting, from then on until the next
  press, since the user asked for a key to hide and unhide it; the watcher keeps that choice in
  its defaults, so a restart keeps it too.
- Every call is recorded with every screen as soon as it starts, and the recording stops when the
  call ends, 30 s after the call app let go of the mic, with no question either way, as the user
  asked on 7.12.2026: "it should just start recording visually and stop automatically". A call is
  an app that `CallDetector` lists, a call app or a browser, holding the mic for 6 s, so a browser
  that takes the mic on any site is recorded too until the mic is free, and the skill asks to
  trash a recording of a minute or less. Telling the others stays the user's part. From 9.11.2026
  only a call in an app or site of an auto list, `~/Litteroi/automaattiset.txt`, was recorded on
  its own, and any other call got a small window that asked "Litteroidaanko?" with Aina, which
  added its app or site to the list, Ääni, Kuva and Ei. A browser call's site was read through the
  Accessibility API, and Firefox gives the URL of its front tab only, so a call whose tab was
  behind another got the window first even on a listed site. The list, the window and the
  Accessibility read went with the change.
- Control-Option-T starts a recording from any app, or stops the one going on, since Litteroi saves
  when it quits, so it also ends a call's recording that should not be kept. The T stands for
  transcribe, which the user picked over the L of Litteroi. It is a Carbon hot key
  (`RegisterEventHotKey`), as are V, A and H, held by the watcher, which runs all the time and
  needs no accessibility permission for them.
- The keys use Control-Option, which the user chose to keep. Apple's guidelines prefer Command and
  avoid Control, but for shortcuts inside an app; these work while the call app is in front,
  where a Command shortcut may be that app's own, and none is among Apple's standard shortcuts.
  With VoiceOver on, they meet its commands, whose default modifier is Control-Option.
- A recording the watcher opened during a call, on its own, from a shortcut or from its menu, is
  for that call and stops when the call ends. Until 7.12.2026 one started from the window or a
  shortcut asked "Lopetetaanko litterointi?" once the call was quiet instead. A recording started
  any other way, such as from Spotlight for an in-person meeting, runs until the user stops it.

## Languages

- Whisper large-v3 is multilingual, so Finnish and English are both transcribed, and nobody
  tells Litteroi which one a meeting is in. Each window of speech is transcribed in the language
  Whisper names for it (WhisperKit's `detectLanguage`, which reuses the window's encoding), so a
  meeting that switches language midway keeps both.
- Whisper names a window's language from how it starts, so the windows are cut where the speaker
  changes: SpeakerKit runs first, and each speaker's turn is cut at pauses into windows of up to
  30 s. A turn starts halfway through the pause before it, or where its speech starts when it
  talks over the previous speaker. Speech under 1 s, such as a "joo" while another speaks, stays
  inside the turn around it. The user's own mic track in a call holds one speaker and is cut at
  pauses only.
- A test clip of 30 s of Finnish, then 42 s of English from two other speakers, lost all of its
  English to broken Finnish with one language for the whole meeting, 19 s of it with windows cut
  only at pauses, and none with windows cut at speaker turns. A speaker who switches language in
  the middle of a turn still loses the rest of that window to the first language.
- The turns make more and shorter windows, and Whisper encodes 30 s for each: a 5-minute Finnish
  podcast clip with two speakers took 129 s instead of 120 s on an M5 MacBook Air, with about
  as many errors, in different places.
- Whisper pads each window to 30 s and can time words in the padding, past the window's own
  audio. In the weekly of 10.12.2026 a call window that ended at 369.7 s gave a "Thank you." at
  395.9 s. It took the label of the speaker talking then and was joined to that speaker's words of
  the next window, said at 376 s to 387 s, before the lines were sorted by start, so those words
  sat at the end of a line that starts at 392.8 s and ends at 387.2 s. The mic track of that
  meeting had 31 words in 11 windows timed 28 s to 30 s after their window's start, past its end:
  "Kiitos kun katsoit videon!" seven times, "All right." and "Joo." twice each and a lone full
  stop. No sound lies under such a word, so a word that starts at its window's end or later is
  dropped, and one that ends past it ends there, which keeps a track's words in the order of its
  windows. A real word Whisper timed that late would be lost with them.
- The meeting's language is the one most of its speech is in, Finnish on a tie. A window Whisper
  names as another language, or one under 5 s, too short to tell from, is transcribed again in
  the meeting's language when it came out in another.
- The user's own track carries their first name, the first word of their macOS account's full name,
  since the user asked for their name rather than Minä; on a Mac with no full name it reads Minä, or
  Me in English. The other labels follow the meeting's language (Puhuja 1, or Speaker 1). The skill
  keeps each line of `korjattu.md` in the language it was spoken in and writes `muistio.md` in the
  meeting's language.
- The app and the watcher show Finnish or English by the user's language order in macOS, from
  String Catalogs (`Localizable.xcstrings`, `InfoPlist.xcstrings`) with Finnish as the source;
  a Mac set to neither shows English.

## Storage

- `~/Litteroi/<yyyy-mm-dd-hhmm>/` holds `mic.caf`, `call.caf`, `screen-<n>-<second>.mov` for each
  display and stretch of screen recording, `.nauhoitus` while the app records,
  `transcript.md` and `transcript.json`, `nimet-ruudulla.txt` and `puhujat-ruudulla.txt` when
  the screens were recorded,
  `nimi.txt`, `lyhenne.txt`, `kysymykset.md` while the skill waits for the user's
  answers, once Claude has finished the meeting `korjattu.md` and `muistio.md`, and the page
  `palaveri.html` with `palaveri.m4a` and a `.mp4` copy of each screen video. Not `~/Documents`
  (iCloud sync) and not inside the app bundle.
- `litteroi-cli status` gives each recording's length from the size of `mic.caf`, so a slip of a
  few seconds stands out from a meeting.
- `~/Litteroi/sanasto.txt` lists terms and names as they should be written, people first, then
  organisations, then terms. The skill adds each name the user confirms and each term it corrects
  when it finishes a meeting, as the user asked, so the next meetings start from them.
- The tracks are 16 kHz mono 16-bit PCM in CAF, about 115 MB an hour each: the rate Whisper
  works at, and a container that stays readable after a crash, which m4a does not.
- The screen videos are QuickTime files written in 5 s fragments, with a still screen's frame
  repeated every 2 s, so a crash or a kill costs their last seconds; before 12.11.2026 it left
  the whole video unreadable. The tool warns about a video that does not open and carries on.
  Their size an hour is not measured yet.
- Each audio buffer is copied before it is converted to 16 kHz: the converter leaves frames it
  has no use for yet in the buffer it was handed and reads them on its next call. Read straight
  from the IO proc's memory, that crashed the app on 12.11.2026 when Core Audio restarted the
  devices as a call ended and unmapped the buffer.
- The watcher deletes `mic.caf`, `call.caf`, the screen videos and the page's copies of them 14
  days after `muistio.md` was written, checked hourly. By then the minutes have been read, and a
  `[?]` or an unnamed speaker checked against the audio; storage limitation (GDPR Art. 5(1)(e))
  asks for no longer. A meeting not finished keeps its audio and videos. Transcripts and minutes
  stay.

## Privacy

- Recording and transcription run locally and need no data processing agreement. The Claude
  step sends text to Anthropic, which does.
- Participants are told at the start of the meeting, including that the screens are recorded.
  The app shows no reminder: telling them is the user's part. Every call is recorded from its first
  seconds, before anyone has been told, as the user asked on 7.12.2026.
- The screen videos show what was shared and the participants' video, so they stay on the Mac
  like the audio: the skill reads only text, and no session opens them. The names read from them
  go to Claude like the names in the transcript, with which of them had the tile that showed sound
  while each line was said, and the other text on the screen does not. One exception, since
  30.11.2026, is the frames that go into the PDF: "pdf should include private screenshots if some
  feature is talked about in the future and now", the user said. The skill picks moments where
  the meeting talks about a feature, `litteroi-cli shot` saves those frames into the meeting's
  `kuvat/`, and Claude looks at each, so those frames go to Anthropic. Claude keeps a frame only
  when it shows the feature and crops it to that part, leaving out other windows, the menu bar,
  the browser's tabs and every camera picture of a person, since the PDF goes to Slack. Since
  1.12.2026 Claude also looks at frames of the call to see who was in it and who spoke, as the
  user asked: "please look at the recording always". The watcher deletes `kuvat/` with the videos
  after 14 days.
- Voice profiles that recognise people across meetings are biometric data (GDPR Art. 9) and need
  each person's explicit consent. Until then, the user names the speakers when the skill asks.
- The transcript goes to Claude with its names. Hiding the names of a hand-written list first
  meant writing the list before the first meeting, and names Whisper wrote in lower case or in an
  irregular form got through anyway.

## Why not OpenWhispr

- OpenWhispr (MIT) already records mic and system audio on-device and labels speakers. On
  2026-10-30 three 5-minute Finnish podcast clips went through `litteroi-cli` and through the
  engine bundled with OpenWhispr 1.11.0: whisper.cpp with ggml large-v3 in Finnish, then
  sherpa-onnx diarization (pyannote segmentation 3.0, 3D-Speaker CAM++) with OpenWhispr's own
  cluster rules. The app's window was not used.
- Text came out about even. Both run Whisper large-v3; most differences were filler words, which
  litteroi keeps as spoken and OpenWhispr tidies into standard Finnish. Each invented words.
- Speakers: litteroi found 3, 3 and 2, OpenWhispr 7, 6 and 5. On the interview clip, a host and a
  guest, OpenWhispr split the guest into three, sometimes mid-sentence, and put quick exchanges
  under one speaker. Told there were 2, it still switched speaker inside a sentence.
- OpenWhispr took about a third less time (210 s against 320 s for the three clips), with its
  model already loaded. Speaker labels are what litteroi adds, so it stays.
- The results were kept in `~/Downloads/litteroi-test-audio/results/compare-openwhispr/`, which
  was gone by 2026-11-23. There is no reference transcript, so the verdict on text is a reading,
  not an error rate.

## Why not a browser's speech recognition

- Browsers recognise speech through the Web Speech API. As of 2026-11-23 Chrome sends the audio to
  Google's server (`www.google.com/speech-api/full-duplex/v1` in Chromium's
  `network_speech_recognition_engine_impl.cc`), and Google does not name the model behind it. Its
  on-device language packs (`components/soda/constants.h`) have no Finnish. Edge sends the audio
  to Azure, Safari hands it to Apple's Speech framework, and Firefox 160 runs NVIDIA's Nemotron 3.5
  ASR Streaming 0.6B on the device for Finnish.
- On 2026-11-23, 50 sentences of the FLEURS Finnish test set, one recording of each, 11.2 minutes
  and 821 words in all, went through `litteroi-cli transcribe` one clip at a time and through
  Chrome 158, which a local page fed each clip as an audio track with the language `fi-FI`. Both
  were scored against FLEURS' own transcription, lower-cased and without punctuation.
- Whisper large-v3 got 6.5% of the words wrong (53 of 821) and Chrome 11.2% (92 of 821), and 1.5%
  and 2.6% of the characters. Whisper made fewer errors on 26 clips and Chrome on 12, with 12
  even. Chrome stayed 1.9 to 7.8 points above Whisper in 95% of 10,000 resamplings of the clips.
  Whisper's 6.5% is near the 7.7% OpenAI's large-v3 chart gives for the whole FLEURS Finnish test.
- Chrome misheard foreign names, such as Kirchner as "gidrichner", and some words, such as
  "asioista" for "ansiosta", and wrote compounds apart, as "hong kongin". Whisper's errors were
  mostly inflections, such as "taisteluiden" for "taistelujen".
- Chrome recognises in real time: the clips took 13.3 minutes, with 2.5 s of waiting after each.
  Its audio goes to Google, which the rule that audio never leaves the Mac forbids anyway.
- Nemotron 3.5 ASR was not run. Its model card gives it 18.3% to 21.2% of the words wrong on FLEURS
  Finnish, with chunks of 1.12 s down to 80 ms, against the 7.7% for large-v3.
- FLEURS is read speech, so no meeting audio was compared. The clips, both transcripts, Chrome's
  page, the scoring script and each clip's errors in `results.tsv` were kept in
  `~/Downloads/litteroi-test-audio/results/compare-chrome/`, which was gone by 2026-12-04.

## Why not a Finnish fine-tune

- GAIK's `whisper-large-v3-fi-dialects` is large-v3 fine-tuned (LoRA, merged) on Finnish dialects,
  parliament speech, FLEURS and VoxPopuli. Its README gives it 19.4% of the
  words wrong on SKN dialect speech against 40.4% for large-v3, and 7.6% against 7.4% on FLEURS.
- On 2026-12-04, 50 sentences of the FLEURS Finnish test set (817 words) and 50 of the English one
  (1,108 words) went through large-v3 and the fine-tune in Hugging Face transformers 5.26, float16
  on the M5 MacBook Air's GPU with greedy decoding, each clip's language detected first, and through
  `litteroi-cli transcribe`. All were scored as above, with hyphens read as spaces.
- On Finnish large-v3 got 7.1% of the words wrong (58), the fine-tune 8.0% (65) and `litteroi-cli`
  7.5% (61); on English 5.1% (56), 5.4% (60) and 5.2% (58). The fine-tune made more errors on 8
  Finnish clips and fewer on 3, and on 7 and 7 English ones. In 95% of 10,000 resamplings of the
  clips it stayed 0.0 to 1.9 points above large-v3 on Finnish and -0.6 to 1.4 on English. Both
  named the right language for all 100 clips.
- The fine-tune misspelled common words, such as "verinteisemmät" for "perinteisemmät" and
  "saaaristoissa", and wrote "kannabissavukkeita" apart. About 40% of each engine's errors fell in
  the clips with numbers, 12 Finnish and up to 16 English ones, which Whisper mostly writes as
  digits and FLEURS mostly spells out.
- So sending Finnish windows to the fine-tune and English ones to large-v3 gains nothing on
  standard Finnish. Its gain is on dialects, which FLEURS does not have, and no meeting audio was
  compared, since no meeting has a transcript a person wrote: `korjattu.md` is rewritten from
  large-v3's own text, so large-v3 would win against it.
- The clips, each engine's text, `results-<engine>.tsv` with each clip's errors and the scripts were
  kept in `~/Downloads/litteroi-test-audio/results/compare-gaik/`, which was gone by 2026-12-09.

## Distribution

- `scripts/release.sh` publishes the GitHub release `litteroi-<build>`: the app,
  signed with Developer ID, notarized and stapled, as `Litteroi.zip`. It is signed with Akira
  Taguchi's own developer account, so macOS names Akira Samuel Taguchi as the developer; a Taito
  United Oy account would need a D-U-N-S number and its account holder.
- The releases are as private as the repository: everyone who can read the repository can download
  them, which includes its outside collaborators, and nobody else. They hold the app and the
  subjects of the commits since the last release, never audio, transcripts or names. Apple's
  notary service receives each app to scan it.
- `litteroi-cli` sits inside the app, in `Contents/MacOS`, so one signature, one notarization
  and one download cover both, and the skill finds the tool at the same path on every Mac.
- Updates come through the skill: typing litteroi first runs `scripts/update.sh`, which pulls
  main for the skill and installs the newest release with `gh` when its build is above the
  installed app's. Everyone who uses Litteroi already needs this repository and Claude Code for
  the transcription, so the updates need no hosting or IT, only `gh` signed in to an account
  that can read the repository. Litteroi lived in `TaitoUnited/ai-library` until 5.11.2026, whose
  releases litteroi-2 and litteroi-3 hold the builds before the move.
- Releases rather than a build on each Mac: macOS keeps the microphone and system audio
  permissions for the app's code identity. An app built on a Mac without its own development
  certificate is signed ad hoc, whose identity is the hash of that build, so every update asked
  for both permissions again. A release always carries the same team's identity, so the
  permissions stay, and colleagues need no Xcode.
- The script installs only an app that Gatekeeper accepts and that carries the team ID
  `VXSNWDR5MY`, so a release asset replaced on GitHub cannot install someone else's code.
- It leaves a checkout alone that is on another branch or has changes of its own in the
  folder, so a developer's own build stays, and it never replaces the app while it records.
- Sparkle would need a feed colleagues can reach without signing in, which a private repository
  is not; it fits once Litteroi has a public repository of its own. MDM would need managed Macs.
- A Mac without the skill gets `Litteroi.zip` by hand, and opening it unpacks the app. There is
  no DMG: the export signs the app with a cloud-managed certificate, but `codesign` would sign a
  DMG only with a Developer ID certificate kept in one Mac's keychain.

## App icon

- `App/Shared/AppIcon.icon`, an Icon Composer file both the app and the watcher use, so Login
  Items shows it for the watcher too. Its layer is a hand-written SVG waveform.
