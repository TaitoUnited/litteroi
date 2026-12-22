---
name: litteroi
description: Finish Litteroi meetings: transcribe, name the speakers, rewrite in Finnish, write the minutes, make the PDF to share in Slack. Load when the user types litteroi or asks to finish, correct or summarise a Litteroi meeting.
---

# Litteroi finish

Run bare, this finishes every meeting under `~/Litteroi` that is not finished yet. The audio and
the screen videos never leave the Mac and no session opens them; the transcript, the names
`litteroi-cli` reads from the screen videos on the Mac and whose tile the call showed as speaking
go to Claude. The exceptions are the frames the session looks at to see who was in the call and
who spoke, as "Asking who spoke" says, and those it picks for the PDF, as "The share in Slack"
says. Nothing from the audio or the screen videos goes under `~/.claude`, the drafts folder
included, which can be synced off the Mac: no frame, crop, contact sheet or clip, and no copy of a
meeting's folder. `shot` saves frames into the meeting's `kuvat/`, a crop or sheet made from them
goes there too, for the watcher to delete with the videos, and a backup, such as one before
`retime`, goes into `~/Downloads/litteroi-test-audio/results/<name>/` and is deleted once the step
has worked. Text, such as a transcript or a handoff, and the PDF to share may go to
`~/.claude/drafts/litteroi/`.

One session holds every meeting that waits. When another open session holds meetings that wait on
the user's answers, this one takes them over: it reads that session's handoff, or writes one into
`~/.claude/drafts/litteroi/` from its transcript, archives that session, and takes a title that
covers every meeting it now holds. When the app refuses the archive, the reply names that session
and asks the user to archive it. On 22.12.2026 a session started for one meeting while another held
four, and the user wrote "you should archive the old one when we do this", then "also the title is
misleading it also includes other litterointis".

## Steps

The tool is `~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli`.

1. Bring Litteroi up to date. The script pulls the Litteroi repository's main for this skill and
   installs the newest Litteroi release from GitHub when it is newer than the installed app, which
   holds the tool. It leaves a checkout alone that is on another branch or has changes of its own in
   the folder, and never replaces the app while it records. Tell the user in a line what it printed.
   When it fails, go on with the tool already installed:

   ```bash
   ~/Projects/litteroi/src/scripts/update.sh
   ```

2. List the meetings. Each line is a stage, `litteroimatta` (recorded), `litteroitu` (transcribed)
   or `valmis` (finished), then the meeting's folder, the recording's length, from its longer
   track, and its name when it has one. A recording of a minute or less is most likely a slip, and
   a mic track that stopped early no longer makes a whole meeting look like one, as it did for the
   hour's call of 18.11.2026 that showed as `21 s`: the reply asks whether to move
   its folder to the Trash with `trash`, and it waits for the answer before steps 4 and 5. The
   meeting being recorded shows as
   `nauhoitetaan (ääni)` or `nauhoitetaan (ääni ja video)`: tell the user which, and leave it
   alone:

   ```bash
   ~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli status
   ```

3. When any meeting is `litteroimatta`, transcribe them all, one after another. The app only
   records, so this is where Whisper runs, and where the names on the screen videos are read into
   `nimet-ruudulla.txt` and whose tile showed sound into `puhujat-ruudulla.txt`; a
   meeting the app is still recording is left alone. A warning that a screen video does not open,
   `näyttövideo ... ei aukea`, means a crash cut it off: its names and tiles are not read and
   the page shows no video for it, which the reply says.
   Whisper takes about 20 minutes per hour of audio on this Mac, so run it with the Bash tool's
   `run_in_background`, tell the user it is running, and go on with the next steps for the
   `litteroitu` meetings meanwhile. When its notification arrives, list the meetings again and
   finish the ones it transcribed:

   ```bash
   ~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli transcribe-pending
   ```

   A `Varoitus` line that starts `Huonepalaveri` means the meeting was held in one room beside a
   call, as "Asking who spoke" says: name the meeting in the reply as one.
   One that starts `Huone puhelussa` means the room was on the call through another device and the
   transcript holds the call track alone, as "Asking who spoke" says too: name the meeting in the
   reply as one.

   A `Varoitus` line about the tracks' lengths names the track that is off, against how long the
   recording ran by the clock. A call track recorded at the wrong rate makes the call side likely
   nonsense: name the meeting and the lengths in the reply, and finish it only once the user has
   had the track repaired or says to go on. A mic track that stopped early, as on 18.11.2026 after
   21 s, when a call app switched the mic's device to another rate, holds none of the user's own
   speech after that, and nothing brings it back: the reply names the meeting, the lengths and
   where the mic stopped, the meeting is finished from what was recorded, and the minutes say the
   user's own lines are missing from then on. From the build of 19.11.2026 on, the app starts the
   mic again and fills the gap with silence, so such a gap shows as a stretch of zeros instead.

   Then put each transcribed meeting's call track in step with its mic track before step 4 reads
   it. This leaves a call track within 1 s of the mic's length as it is, and moves one that started
   late or got too much silence, with the call's lines in the transcript. The reply names each
   meeting it moved and by how much, and each it refused, whose questions then play the call's
   lines at times that may be off. On 9.12.2026 the user heard the voices of a huddle of 7.12. out
   of step on the answer page, whose call track ran 16.4 s long, and wrote "tässä huomaa taas että
   nuo äänet on epäsynkassa":

   ```bash
   ~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli retime ~/Litteroi/<meeting>
   ```

4. Read each `litteroitu` meeting's `transcript.md`, its `nimet-ruudulla.txt` and
   `puhujat-ruudulla.txt` when it has them, and `~/Litteroi/sanasto.txt`, name the meeting as
   below and write `korjattu.md`, with the
   speaker labels the user has not named yet left as they are. Then write the questions about who
   the speakers are, the meeting's name when it is still open, and each `[?]`, `[epäselvä]` and
   `Epäselvä` speaker that hearing it again leaves, as below, into the meeting's `kysymykset.md`,
   quoting the lines of `korjattu.md`, and write the meeting's page, which also writes the one
   page where the user answers the questions of every meeting that waits, as "The page" says.
   The reply gives the one page's address, names each meeting on it by its date and name with its
   count of questions, says to answer on that page and paste the prompt that its button, or
   `Enter` from the last answer, copies, and ends the turn there. That reply still ends on a
   question, as every reply does, such as whether the answers on the page are given, and no button
   under it takes every guess at once: the page is where the user answers.

5. Once the user has answered, by the page's prompt or in the chat, put the names into
   `korjattu.md`, write `muistio.md`, add to the glossary as below, delete `kysymykset.md` once
   nothing in it is open, write the page again and copy the meeting to its project. The one
   page's prompt holds a block per meeting, each opening `litteroi, vastaukset palaveriin
   <folder>`, and each block answers its own meeting. The answer
   `kyllä` takes the question's guess or its recommended answer. A question the prompt leaves
   open, `ei vastausta, jää auki`, stays in `kysymykset.md` and is asked again with its context.

6. Make each meeting finished in step 5 ready to share in Slack, as below.

7. Reply with each meeting's page address and its share, and while any meeting still waits for
   answers, the one page's address as step 4 says. A meeting still transcribing in the
   background is named with the run it waits on; finish it when the run's notification arrives.

Every reply names each meeting by its date and its name, such as 3.11. Viral Vegans x Taito
United, never by its folder alone.

## Following a meeting being recorded

When the user asks to read or follow a meeting while it is still being recorded, such as to write
its minutes during it, start the live text with the Bash tool's `run_in_background`, and read the
meeting's `live.md` whenever the user asks what was said. Each line comes about half a minute
after it was said, with its time and no speaker. Started midway, it transcribes from the start
first and catches up at about three times the speed of speech; `--from <second>` starts later. It
ends by itself once the recording does. The meeting stays `litteroimatta`, and the steps above
finish it afterwards as usual:

```bash
~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli live
```

## The page

`litteroi-cli page` writes `palaveri.html` into the meeting folder: the questions, the minutes and
the whole transcript, the corrected one once it exists. Every timestamp on it plays the meeting
from that moment, and the screen videos show what was on screen then. The first run mixes the two
tracks into `palaveri.m4a` and copies each screen video as an `.mp4`, which Firefox plays.

Each numbered question in `kysymykset.md` gets a field on the page for its answer, such as a name,
the same person as another label, a mix of two voices or don't know; a term for the glossary or a
note, such as part of a line being someone else's, goes into the answer it belongs to. Its
buttons, one under the last question and one in the header beside the count of answers, copy the
answers given so far as a prompt that starts `litteroi, vastaukset palaveriin <folder>` and gives
each answer by its question number. The page keeps what the user typed under each
question's own line, so a new round of questions starts with empty fields: on 2.12.2026 it had
kept the speaker answers of the round before under the same numbers. An answer that is feedback on
a question rather than an answer to it, such as a clip or quote too short, does not stay in its
field: fix the question and rewrite its own line, such as with what Whisper heard over the longer
quote, so the page opens that field empty. The user, 3.12.2026: "jos annan palautetta älä jätä
sitä tuonne fillattuna", after a reply asked them to type over "liian lyhyt pätkä taas lopusta"
in question 1.
The page opens with the cursor in the first unanswered question's field.
The cursor stays in an answer. `Enter` moves it on to the next question's field and pauses the
meeting, and from the last answer it copies the answers. In an empty answer `Enter` takes the
guess without writing in the field, which then shows `kyllä` greyed out, and the prompt gives that
answer as `kyllä`. `Shift+Enter` moves the cursor back to the previous question's field. `Ctrl+P`
plays and pauses, `Ctrl+L` plays the asked line, and a click on a timestamp inside a question
plays it and keeps the cursor in that question's answer. The selected question lists these keys.

Every `page` run also writes `~/Litteroi/vastattavat.html`, the one page: the questions of every
meeting that has a `kysymykset.md`, oldest meeting first, each under its date and name with its
own count beside the page's, and a meeting drops off once its `kysymykset.md` is deleted and
`page` runs again. Each meeting's clips play its own audio and screens, `Enter` and `Shift+Enter`
run on across meetings, `Ctrl+P` and `Ctrl+L` act on the selected question's meeting, and its two
buttons copy one prompt with each meeting's block as the meeting's own page copies it. Answers
typed on a meeting's own page show on the one page and back. `page` prints the meeting's address,
then the one page's.

A quoted line under a question plays from where its quoted part is said, by the word times in
`transcript.json`, and the user reads along, so the quote shows every word its clip plays. A
quote that ends in punctuation plays to its own last word, so run each quote past its mark to the
end of the sentence, or to a clause end when the sentence would play over about ten seconds, and
end it with that punctuation. A quote cut midway or ending in `[epäselvä]` plays on to where
Whisper's punctuation ends the sentence, at most five seconds on, else to the last clause end
within them, words the quote does not show. Quoted last words that Whisper heard otherwise play as
many words more, every clip plays a second and a half more, and an `[epäselvä]` that opens the quote
plays from the start of its clause. The user asked for these: "18 does not cover enough time at
the end for me to figure out what the word could be" on 1.12.2026, of a quote that ended
`VPN-[epäselvä]`, then "the audio cut after omaan" and "again the audio cut after mahdollisia" on
2.12.2026, of quotes that stopped at their last word Whisper had heard alike, "liian lyhyt pätkä
taas lopusta" the same day, of `käytettävämmän [epäselvä]`, whose clip stopped at the comma after
the unclear word, and "liian lyhyt pätkä 1. kohtaan tekstin puolesta" on 3.12.2026, once that clip
played the rest of the sentence and its quote did not show it. On 7.12.2026 six clips of three
meetings still ended too soon, "liian lyhyt klippi lopusta" three times and "liian lyhyt leike
lopusta" once, when every clip played half a second more. A transcript from before 10.11.2026 has
no word times and its quoted lines play from the line's start; this adds them, at about 20
minutes per hour of audio:

```bash
~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli words ~/Litteroi/<meeting>
```

Every reply that asks for answers gives the one page's `file://` address, never each meeting's,
and names each meeting on it by its date and name with its count of questions. The user wrote on
5.12.2026, in answers to one page, "litterointi should probable have just all litteroitiavat
things in one html in thef uture", when three meetings waited on three pages. A reply that
finishes a meeting gives that meeting's page address. Each address has the full path from the
root and stands in a `text` block of its own on one line, which the user copies into Firefox's
address bar, since the desktop app sends a click on a `file://` link to its side pane:

```text
file:///Users/<user>/Litteroi/vastattavat.html
```

```text
file:///Users/<user>/Litteroi/<meeting>/palaveri.html
```

```bash
~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli page ~/Litteroi/<meeting>
```

The tool mixes `palaveri.m4a` so that a faint mic is heard: it raises the mic track, by 40 dB at
most, until the words the transcript has from it reach about -22 dB, and leaves a mic that is loud
enough as recorded. On 23.11.2026 three people sat around one MacBook and the mic heard the room
so faintly that the page's speech measured -58 to -68 dB: the user heard nothing, and the mix was
raised by hand that day. No reply measures or mixes the audio by hand now. A page written before
the build of 23.11.2026 keeps its old mix until its `palaveri.m4a` is deleted and the page written
again. Where both tracks hold the room, the page plays only the track its transcript came from:
the mic in a room meeting and the call where the room was on the call, since the two together play
each voice twice about a second apart.

## The meeting's name

Each meeting gets a name. When a calendar connector is there, it is the title of the user's own
event that runs at the recording's start, the folder's name, or starts within 15 minutes after
it, and that event's attendees are the people who may have spoken. Without such an event, name
the meeting from the transcript and ask the user in step 4 to confirm it, with that name as the
recommended answer. Write the name into the meeting's `nimi.txt`, which the page, `status` and
the project's copy show.

Write a short name into the meeting's `lyhenne.txt` too, which names the PDF to share: the kind of
meeting in a word, then a word or two for the meeting, such as `daily int-meks`, which gives
`daily-fri-20-nov-2026-int-meks-transcription.pdf`. Its words are English, as `ext` for external is,
so an internal meeting is `int`: "käytä jotain toista lyhennettä sisäiselle englanniks ku ext on
external", the user said on 4.12.2026 of `checkin sis-meks`. The kind is what the user calls the
meeting, which can differ from the event's title: the user calls the Monday "Sisäinen: Meks status"
a weekly. Take both from the project's memory when it names them for the series; otherwise pick
them, and when unsure ask in step 4 with the pick as the recommended answer. Two meetings of one day
get short names that differ, so neither PDF replaces the other.

## Asking who spoke

The user's own lines carry their first name, the first word of `id -F`; a transcript from before
5.11.2026 labels them `Minä`, or `Me` in English, and `korjattu.md` gives them the first name
instead. For every other speaker label, `Puhuja 1` or `Speaker 1` and so on, give Claude's guess
with what it rests on, then the context of one or two of that speaker's lines, picked to show who it
is, such as a greeting by name or the speaker's own topic: the line before, the speaker's line and
the line after, each with its timestamp and label, a long line cut to its part that matters with
`...`. List the speaker's other short lines with their times; no time to listen from, since the page
plays each quoted line from its quoted part. Number each meeting's questions from 1, in the order
the meeting reached them: by the time of each question's earliest line, quoted or listed, so the
page reads from the start of the meeting to its end. A question asked again or added in a later
round takes its place by time among the rest, and all are numbered anew: on 4.12.2026 the mark
questions were added after the speaker questions, and the user answered "jatkossa nää kysarit sais
tulla kronologisesssa jarjestuksessa". `relisten.py --check` names each question out of that order.
Each meeting's block of the prompt names its folder, on the one page as on its own, and in the chat
the questions stand under each meeting's folder name, so a number need not be unique across
meetings. Ask too about a name the
transcript spells two ways or that Whisper may have misheard. Before `korjattu.md` is written, each
such name or term, such as a company, a product or a place, is searched on the web as well as in the
project's Slack, mail and repository, and `korjattu.md` takes the spelling a source gives. A
question is asked only about what the search leaves open, with the spelling found as its guess and
the source on its line. On 24.11.2026 a question asked how to spell the company Whisper heard as
AdaFi, which a web search finds as Adafy Oy, and the user answered "ens kerralla web searchaa claude
litteroinnin aikana tollaset". The user may confirm a guess, give a name, say two labels are one
person, say a label mixes two people, call its lines unclear, which makes them `Epäselvä`, or say
they do not know; a question the user cannot settle from the text is asked again with its context.

A guess at who says a line, or each part of a line that holds two voices, reads the lines around
it as a conversation first: who in the meeting would say that to whom, given each person's role
and the work each did, and whether the next line answers it. On 30.11.2026 a question guessed that
the user, a developer of the app, asked the designer "Eikö tää oo sun designista?" about a view
copied from the client's old app, and the user answered "emma kysyy designista. clara vastaa: ei
suoraan. cmon yritäppä ens kerralla pohtia vähän onko dialogissa järkeä clauden puolella ens
kerralla". Claude's reading: a question comes from someone who does not know its answer, so the
one who built what it asks about is an unlikely asker, and someone who did neither the work nor
the design, such as the project manager, is the likelier one.

A `transcript.md` whose first line under the title starts `Huonepalaveri:` is of a meeting held in
one room while a call ran on the Mac, as on 23.11.2026, when three people sat around one MacBook and
a colleague's laptop was in the call, or on 7.12.2026, when a colleague beside the user was muted in
the call. The mic held two or more voices while the call was silent, so the tool left the call track
out and told the speakers apart on the mic track: every label is a voice in the room, or one the mic
heard from the Mac's speakers. The line says how many voices there are and
whether one got the user's first name: the voice that was 6 dB or more above the others on the mic,
so most likely the one sitting at the Mac. That is a guess from one meeting, so ask about the user's
own label too in such a meeting, with that as its guess, and when no voice got the name, ask which
label is the user. The line itself stays out of `korjattu.md`, and the minutes say under `Puhujat`
that the meeting was held in one room and that the speakers were told apart by voice from one mic,
so a short line or one said over another may carry the wrong name. A person the call shows who gets
no voice was there and did not speak: the minutes name them under `Puhujat` as present without a
line, and no question asks about them. "mitä toi ees tarkoittaa? siellä ne oli vaikka eivat
puhuneet", the user answered on 5.12.2026 to whether two such people should be left out of the
speakers.

A `transcript.md` whose first line under the title starts `Huone puhelussa:` is of a meeting whose
room was on the call through another device, such as a speakerphone on a colleague's computer,
while the user's Mac was in the same call, as on 3.12.2026. The call track then held the room's
voices too, a moment after the mic heard them, so the tool left the mic track out: every label is a
voice on the call track, someone in the room or someone at the far end, and none carries the user's
name, so ask which label is the user. The line itself stays out of `korjattu.md`, and the minutes
say under `Puhujat` that the room was in the call through one device and that the transcript is the
call's sound alone, so what was said in the room while that device was muted, or before it joined,
is missing.

When the mic track holds no speech, or only what Whisper makes of silence, such as `you`, check
the track before any reply or the minutes say why. A stretch in which every sample of `mic.caf`
is zero means Litteroi got no sound from the Mac's mic at all, since a live mic never gives exact
zero; this lists each one over 5 s with its start and end in seconds:

```bash
ffmpeg -hide_banner -nostats -i ~/Litteroi/<meeting>/mic.caf \
  -af silencedetect=noise=-85dB:d=5 -f null - 2>&1 | grep silence_
```

Of the meetings up to 17.11.2026 only two had such a stretch. In the 5.11. daily it ran from
00:23:54 to the end, from the moment the MacBook's lid closed, which cuts its built-in mic. In
the 17.11. daily it ran from start to end with the lid open, while Meet in Firefox ran Apple's
voice processing on the same built-in mic. While a call app does that, macOS hands the mic to
other apps as 3 channels with a discrete layout, and Litteroi's conversion to 16 kHz mono turns
those into zeros with no error, as a test on 17.11.2026 showed; the user's mute in the call plays
no part. Litteroi mixes such input down itself from the build of 17.11.2026 on, so a zero mic
track from a later meeting has another cause. From the build of 19.11.2026 on, the app fills a
gap in which the mic gave it nothing, such as while the mic's device changed, with zeros, and its
own log names each gap, with `mic gave no sound`, `mic back after` and `mic restarted after a
configuration change` lines; this reads them for the hours the meeting ran:

```bash
/usr/bin/log show --start "2026-11-19 09:00:00" --end "2026-11-19 10:00:00" --style compact \
  --predicate 'process == "Litteroi" AND eventMessage CONTAINS "Litteroi: mic"'
```

The reply names each stretch as a recording fault with what the Mac's log shows for it, such as a
`Clamshell state changed` line of `loginwindow` or one of Litteroi's own lines, and the minutes say
the mic recorded nothing then and guess at no line of the user's. The user asked for this check on
17.11.2026.

`nimet-ruudulla.txt` lists the names the call app showed on the screen, one a line with when each
was first and last on screen, and the calendar event lists who was invited. Both say who was in
the call, not who spoke a line, so a guess still rests on the lines. The screen does not show the
call the whole time, so a name on the screen that the event does not list, or that matches no
speaker, is text from another window, such as a document, and no question names it: "joo se on
tekstiä toisesta ikkunasta aina ota huomioon että ruudulla ei valtsii oo koko ajan puhelu", the
user said on 20.11.2026, after a question asked whether to leave out such a name. Someone in the
event who matches no speaker is named in the questions, so the user can say whether they spoke.

Before the questions are written, look at the screen video: a frame from early in the call, and a
frame at each label's quoted lines, which `shot` saves into the meeting's `kuvat/`:

```bash
~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli shot \
  ~/Litteroi/<meeting> 00:03:30 00:23:20 00:56:35
```

The call's tiles name who was in the call, those without a camera too, and the tile the call app
outlines, or the one face that talks, shows who speaks. A guess rests on that first and on the
lines after it, in Teams, Signal and every other call app the tool reads no outline from: "its jan.
please look at the screen theyre clearly the only one speaking and opening their mouth", "please
look at the screen in the future its clearly mitja" and "mikael is in the call as you can see
please look at the recording always", the user said on 1.12.2026, after a Teams question guessed
Tero Kotti, who was not in the call, and asked whether Mikael Kemppainen had been there. A frame
of another window says nothing about the call: take another moment. A screen video recorded
before the build of 2.12.2026 runs about three seconds ahead of the audio, since the app named it
from when screen recording was asked for and its first frame came later: on 30.11.2026 mouths
moved 2.5 to 3.3 s before the mic and the call tracks had their words. For such a recording look
at the frames three seconds before a line's time, or rename `screen-<n>-<s>.mov` and its `.mp4`
three seconds on, as was done for 30.11.2026. A word the shared screen
shows, such as ON-numero on a Planner task, settles what Whisper misheard. These frames go to
Anthropic like those of the PDF.

`puhujat-ruudulla.txt` says whose tile in Google Meet showed sound while each label's words were
said, read from every frame of the screen videos: by the level meter in the tile's top right
corner, three dots that rise into bars, and by the tile's outline where it has no meter, as the
user's own tile never has. Its first lines hold one speaker label each, tab-separated: the label,
the seconds of its words, the seconds of those in which a tile showed sound, then each name on
those tiles with its share of the shown seconds, as in `Puhuja 2	178 s	99 s	Emma Hammer 97 %`.
After an empty line come the transcript's lines with half a second or more shown: timestamp,
label, shown seconds and names. A meeting transcribed before the build of 4.12.2026 has the file
from outlines alone, or before 17.11.2026 not at all, and gets it read again in a few seconds
with:

```bash
~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli speakers ~/Litteroi/<meeting>
```

- A label with 10 s or more shown and one name at 70 % or more gets that name as its guess, and
  the question's own line says so with the share and the seconds, as in `Emma Hammer, jonka
  ruudussa näkyi ääntä 97 % ajasta (99 s / 178 s)`. In the seven Meet meetings finished by
  17.11.2026 all 15 such labels had that name in the minutes, read from outlines alone.
- Every label is still asked about, however sure its tile: the user chose that on 17.11.2026,
  since their own voice can come through the tile of a colleague in the same room, which only
  they can tell from the quoted lines.
- With fewer seconds or a lower share the tile is a hint beside what the lines say, and the
  question names both. Of 9 such labels, 6 had the top name in the minutes.
- A label with many shown seconds split between two names likely mixes two people: ask that,
  and take each line's speaker from its own row when the row has 5 s or more shown and one
  name at 80 % or more, which matched the minutes on 65 of 66 lines read from outlines alone. A
  row with less matched on 60 of 73, so it decides nothing alone.
- A tile shows whose microphone carried the sound, not whose voice. Two people in one room
  speak through one tile, or through none when both are muted. A short line said while someone
  else talks shows the tile of the one talking. The Mac never plays the user's own microphone, so
  the user's tile is left out for every label but their own.
- The tool times a tile by its level meter, which moves with the voice, and leaves out the outline
  of a tile whose meter showed sound: Meet moves its outline up to 6 s after the voice starts, a
  median of 1.8 s over 48 voice starts in the call of 24.11.2026 and 3.2 s over 11 on 3.12.2026,
  and drops it a median of 2.3 s after the voice stops. The bars show for about half of the time a
  voice speaks, so a label has fewer shown seconds than its speech. A tile with no meter still
  counts by its outline, so the user's own tile lags as before, and a tile Meet has not outlined
  once in the video is not read. On four calls, in turns of under 4 s the tile shown was the
  speaker's for 84.5 % of the shown seconds, against 66 % from outlines alone, so the row of a line
  of a few seconds said between other voices is a hint and decides nothing alone. A question that
  names a tile for such a line rests on the frames `shot` saves at its words and at each second up
  to three seconds after them, and says what the meter and the outline show at which second, never
  that the call outlined a tile while the line was said. On 3.12.2026 a question said Meet
  outlined Clara's tile at 00:00:44, where the video showed Emma's outline until 00:00:47, and the
  user answered "what. eikä kehystänyt. yhdistä tarkemmin äänen ja visuaalin ajoitus".
- In a room meeting, one whose `transcript.md` starts with a `Huonepalaveri:` line, a tile
  is no evidence for anyone in the room. On 23.11.2026 the one laptop in the call heard all three
  people, so every label had its owner's tile at 100 %. A question there gives no tile as a guess
  or as what a guess rests on; only a tile of someone who was not in the room counts, for a voice
  that came through the call.
- In a meeting whose `transcript.md` starts with a `Huone puhelussa:` line, everyone in the room
  spoke through the tile of the device that carried the room. That tile tells the room from the
  far end, and no one in the room from another.
- The file knows only the time Meet's tiles were on the screen, which the shown seconds show:
  while the user looked at another window there is nothing, and a tile whose name is hidden or cut
  short is left out. Teams, Signal and other call apps are not read, so for those, and for a label
  with no shown seconds, the frames the session looks at carry the guess.

`kysymykset.md` holds the same questions as a numbered list in Markdown, each context line a
sub-item in the transcript's own form, `[00:12:06] **Puhuja 2:** text`, so the page plays it.
The label a question asks about stands in bold on the question's own line, as `**Puhuja 2**`:
the quoted lines with that label are the ones `Ctrl+L` plays, and every quoted line when none has it.
Put each question as its guess or its recommended answer, so that yes takes it, since `Enter` in
an empty field answers `kyllä`: `Jätetäänkö X pois?` when leaving X out is recommended, never a
question whose yes means the other choice.

A question, its quoted lines and its field fit on the page's first screen without scrolling. The
question's own line is the label, the guess and what it rests on, in at most 250 characters. The
question mark follows the guessed name, as `**Puhuja 4**: Ville Suvilaakso? Meks Ulkomainonta Oy:n
Ville...`, so it does not read as a doubt about the organisation: "why is the meks in question
marks?", the user asked on 1.12.2026 about `Ville Suvilaakso (Meks Ulkomainonta Oy)?`. Under
it stand at most three quoted lines, each under 170 characters, two lines of the page's column,
and at most six other times. What a yes does to single lines, such as which lines of a mixed
label get which name, stays out of the question: step 5 works that out by the rules of
`korjattu.md`, and the minutes say it.
A point that needs more room is split into several questions. `kysymykset.md` has no text above
its first question: what the user should know about the recording, such as a broken screen video
or how many lines were left out, goes in the reply.

Every mark gets a question in every meeting, after the speakers, whether or not it changes what
was said, and so does each line with the speaker `Epäselvä`: "lets go over ? and epäselvä as
well", the user asked on 1.12.2026, then "yes every meeting", and "no wait what theres again
epäsevlä and question marks here" on 4.12.2026, of the finished 3.12. check-in, whose questions
had left 14 marks unasked. A finished transcript holds a mark only where the user's answer kept
it. Before the questions, hear the marked lines again. This script cuts each from `mic.caf` and,
when it has sound, from `call.caf`, transcribes the clips in one run per track and writes each
line's hearings into the meeting's `uudelleen.txt`:

```bash
python3 -I ~/.claude/skills/litteroi/relisten.py ~/Litteroi/<meeting>
```

It took 1 min 40 s for 9 lines of the check-in, so a meeting with dozens of marked lines waits for
the user's go, asked with its memory and its time at that pace, as heavy Litteroi runs do. A reading
two hearings share, or a hearing that fits its sentence where Whisper's first did not, settles its
mark without a question, as `IT-osastolle` and `niiden purkkia` did in the check-in. A mic line that
overlaps a call line in time and repeats its words is that call line heard in the room and stays out
of `korjattu.md`. The question on a mark that stays gives the hearings that differ. Before the page
is written, this lists each mark no question names the time of, and it must list none:

```bash
python3 -I ~/.claude/skills/litteroi/relisten.py --check ~/Litteroi/<meeting>
```

A quote about a mark shows the sentence the mark stands in from its start, or at least the eight
words before the mark when the sentence starts further back, and keeps to 170 characters by
cutting words after the mark first, so the user hears what leads up to it: on 7.12.2026 the user
answered "ens kerralla tarviin lisää tekstiä tuohon että osaan katsoa onko oikein" to a quote
`...[epäselvä], vaan miten tehdään.`, "sama issue tässä että kuunneltava teksti alkaa ..." to one
that opened `...[epäselvä] loopin`, and "liian vähän tekstiä alusta" to a third.

Each question asks about one mark, and its quote shows no other mark: it is cut with `...` before
one, and the words it runs on to past its own mark leave out another question's mark: "its very hard
to tell you which question im answering to", the user said on 2.12.2026, after answering "remove the
? from the second one" to questions that held two or three marks. The question names the speaker in
bold, puts the reading it recommends so that yes keeps it, and gives Whisper's words from
`transcript.md`. No mark stays: the question offers a guess in the mark's place when the lines
around it or a hearing give one, else the mark's removal, as `**Ville Suvilaakso** 00:48:51:
poistetaanko [epäselvä] kohdasta "tässä VPN-[epäselvä]"? Whisper kuuli "tässä VPN-pälin purkissa"`,
and never whether to leave it unclear: "älä koskaan jätä mitään epäselvää. poista epäselvä pois.
lause on järkevä", the user answered such a question on 5.12.2026. An `[epäselvä]` whose sentence
reads as Finnish without it is taken out with no question, with a comma or a doubled word it leaves,
as `Tai, [epäselvä], onko se selainkohtaiset asetukset?` becomes `Tai onko se selainkohtaiset
asetukset?`, and one whose sentence then lacks a word, as `sellaisen sisäisen [epäselvä].`, is
asked: on 5.12.2026, when 47 of 115 open questions only asked to remove a mark, the user answered
"Yes, remove them" to whether to remove those without asking. In step 5 a yes takes the `[?]` off or
the `[epäselvä]` out, words given replace the passage, and the minutes change where their meaning
did.

## korjattu.md

The transcript as Finnish or English that a reader understands, each line kept in the language it
was spoken in. Whisper mishears words, breaks inflections, runs words together and fills a
silence with stock phrases, so Claude reads every line against the lines around it, the glossary
and the user's answers, and writes what the speaker most likely said. The user asked for this:
a line that does not read as Finnish is a line they cannot use. `transcript.md` keeps Whisper's
words, so nothing is lost.

- An English word, phrase or sentence said in a Finnish line stays as it was said, in English,
  and is never translated: "lead you on or anything. pidä englanti engalntinä älä käännä toleen",
  the user answered on 7.12.2026 to a question that offered "Toivottavasti en ole johdatellut
  sinua harhaan" where a hearing gave "I hope I didn't lead you on anything".
- A short English word or phrase that Whisper writes in a Finnish line, such as `Okay`, `Okay,
  so`, `Yeah`, `Wow` or `Thank you`, is first read as Finnish by its sounds, as `Okay, so...` was
  `Ainii joo`, and stays English only when a second hearing gives it too; otherwise it gets `[?]`
  and a question, or goes when its line reads without it. "älä vaihda noin herkästi englanniks",
  the user answered on 14.12.2026 to a question on the check-in of 10.12., whose `korjattu.md` had
  kept Whisper's `Okay, so...`, `Wow, okay` and `Okay.` where nothing English was said; a second
  hearing then turned that meeting's unasked `Yeah.` at 00:12:44 into `Joo. Joo.`
- Keep the lines in their order, each with its timestamp, and never merge or split one. Leave out
  a line with nothing meaningful in it, as the user asked: what Whisper made up in a silence, such
  as "Kiitos kun katsoit videon!", "Amen" or "Thank you" on the user's own track, the words of
  music before or after the meeting, and a line where no reading makes sense at all. Never write
  a line that holds only `[ei puhetta]`, `[musiikkia]` or `[epäselvä]`. A short reply such as
  `Joo`, `Jep` or `Huomenta` is speech and stays, however short, since it can be an answer, as
  the user said.
- Replace each speaker label with the name the user gave for it, and the user's own label with
  their first name. A label the user did not name stays as it is.
- A line whose speaker cannot be told, because people talk over each other, there is noise or
  Whisper put several voices under one label, gets the label `Epäselvä`, or `Unclear` in English,
  as the user asked. So do the `Tuntematon` and `Päällekkäin` lines, `Unknown` and `Overlapping`
  in English, unless their content shows who speaks. When the user says a label mixes two people,
  each of its lines whose content shows the speaker gets that name and the rest get `Epäselvä`. A
  line that holds two known speakers gets both names, such as `Emma ja Clara`, and the minutes say
  where the second one starts.
- Rewrite every word or phrase that makes no sense in its sentence into what the speaker most
  likely meant, such as a misheard term or name, a broken ending, an adjective whose case does
  not match its noun's, as `Kiva viikonloppua` for `Kivaa viikonloppua`, or a word Whisper made
  of two, until the line reads as understandable Finnish. A line that is already a whole phrase,
  such as a greeting, is read for this too. Keep the speaker's own wording where it already
  makes sense, with its filler words and spoken forms such as `mä` and `et`: this fixes the
  hearing, it does not turn speech into written Finnish.
- Put `[?]` after the words of a fix that is a guess. A fix that the lines around it, the
  glossary, the screen or a source settle is no guess and gets none, such as Whisper's `Orangin`
  for OrangIT or `ideet` for ID:t: "why is there question mark in OrangIT:llä?", the user asked on
  1.12.2026 about such a fix. A word Whisper heard that fits its sentence is no fix and gets no
  `[?]`, and no question offers another word for it because the topic suggests one: "what. it was
  clearly laitteet", the user said on 2.12.2026 of a question that doubted Whisper's `laitteet` in
  favour of `sisällöt`.
- Before a passage gets `[epäselvä]`, read Whisper's word by its sounds as a Finnish word,
  inflection or idiom one or two letters off, and look a candidate up in the Finnish Wiktionary,
  `https://fi.wiktionary.org/w/index.php?title=<word>&action=raw`: Whisper's `kindhalla` was
  `kintaalla`, "lähellä, äärellä", which the user had to supply on 2.12.2026. Where no reading
  makes sense, write `[epäselvä]`, or `[unclear]` in English, in place of the passage, never
  Whisper's nonsense.

## muistio.md

The minutes, in the language most of the transcript is in, in this shape. In English the headings
are `Minutes`, `Speakers`, `Summary`, `Decisions`, `Action items` and `Unclear points`:

```markdown
# Muistio <meeting folder name>: <meeting name>

## Puhujat

- Puhuja 1: Matti Meikäläinen.
- Puhuja 2 ja Puhuja 3: Liisa Virtanen.
- Puhuja 4: ei tiedossa, puhuu asiakkaan puolesta 00:14:40.

## Tiivistelmä

Muutama kappale siitä, mitä palaverissa käsiteltiin.

## Päätökset

- Mitä päätettiin (00:21:05).

## Tehtävät

- Matti Meikäläinen: mitä tehdään ja milloin (00:25:30).

## Epäselvät kohdat

- 00:30:12: mikä jäi epäselväksi ja miksi.
```

Leave out a section with nothing in it.

The minutes state only what a line of `korjattu.md` says. An answer the recording does not hold,
such as one read from how the asker reacted to it, goes under `Epäselvät kohdat` with the time of
the question, never into the summary as a fact: a later session plans on what the minutes say.

## The project's copy

Once `muistio.md` is written, the meeting is copied as one Markdown file, the minutes and then the
corrected transcript, into the Claude Code project it belongs to, so later sessions there can
read it. The copy goes to `meetings/` beside that project's memory folder, outside `memory/`,
since the memory of a team's repository is shared with colleagues and a meeting is not:

```bash
~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli export \
  ~/Litteroi/<meeting> ~/.claude/projects/<project key>/meetings
```

The project key is the project's folder with every `/` and `.` as `-`, as the folders under
`~/.claude/projects` show, such as `-Users-<user>-Projects-meks-manager` for the MEKS meetings.
Pick the project from what the meeting is about and the user's earlier answers. When no project
fits or two do, ask in the questions of step 4, with a recommended answer; a meeting the user says
belongs to no project gets no copy. The first time a project gets a copy, add a note `meetings.md`
with `share: no` to its memory that says where its meetings are, and an index line for it in its
`MEMORY.md`. The copy is written again whenever the meeting is.

## The share in Slack

Every finished meeting ends with a share the user posts in Slack. Slack cuts a message at 40,000
characters, less than an hour of transcript, so the transcript goes as a PDF, which the tool writes
into `~/Downloads/litteroi/` and whose path it prints:

```bash
~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli pdf --minutes \
  ~/Litteroi/<meeting> ~/Downloads/litteroi
```

The PDF is A4, named from `lyhenne.txt` such as `daily-fri-20-nov-2026-int-meks-transcription.pdf`,
and holds the title, a
note that a machine transcribed the recording and Claude corrected it for reading, the whole of
`muistio.md` and every line with its time; without `--minutes` it holds only the speakers of
`muistio.md`. Read it and look at every page before the reply hands it
over.

`~/Downloads/litteroi/` holds only the PDFs that a step of the reply still has the user post.
Before each reply, every other PDF there, one the channel shows posted, one of a meeting whose
share the user declined, or one no step hands over any more, moves to
`~/.claude/drafts/litteroi/shared-pdfs/`: "also dont leave old transscriptions in download
litteroi kansio", the user wrote on 7.12.2026, when 16 PDFs from 5.11. on were still there.

The PDF shows the screen where the meeting talks about a feature, such as a view of the app, a
bug or a design, while the screen showed it: "pdf should include private screenshots if some
feature is talked about in the future and now", the user said on 30.11.2026. Before writing the
PDF, pick from `korjattu.md` each stretch that talks about a feature and a moment or two in it,
and save those frames, which `shot` writes into the meeting's `kuvat/` and whose paths it prints:

```bash
~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli shot \
  ~/Litteroi/<meeting> 00:14:40 00:17:20
```

Look at each frame, and keep one per view that shows the feature being talked about; leave out a
frame of something else, such as Slack's channel list or a mail. Crop each kept frame to the part
that shows the feature, with `@left,top,width,height` in shares of the screen, such as
`00:17:20@0.09,0.14,0.55,0.72`, and look at the crop again. The PDF goes to Slack, so a crop leaves
out the menu bar, the browser's tabs and address bar, other windows, Slack's sidebar and threads,
search fields and every camera picture of a person. Then list the frames in the meeting's
`kuvat.txt`, one a line, such as `[00:17:20] 0.09,0.14,0.55,0.72 Sisällön ajastus uudessa
Managerissa`, with a caption in the meeting's language that says what the picture shows and
where, and `pdf` puts each under the line said at its time. A meeting with no screen video, or
whose screen showed no feature it talked about, gets no `kuvat.txt`. The reply names each picture
by its time and caption. The watcher deletes `kuvat/` with the videos after 14 days, so a PDF
written after that warns that it found no frame and holds no pictures.

The share is a post, or a reply in a thread, with the PDF attached and no text drafted for it:
"ei tarvii antaa tollasia tekstejä vaan filut riittää. pasteen ne", the user said on 14.12.2026,
after a reply gave each attendee's tasks as lines to post with the PDFs of two meetings. Those
lines had come from "but you can tell what people should do today" on 20.11.2026.

The place is the one the project's memory names for the meeting, such as its note on meetings.
Without one, search Slack, private channels and DMs included, for where the attendees talk, such
as a thread where the organiser posted minutes, ask in the reply with a recommended answer, and
write the answer into the project's memory, so the next meeting of the series goes there too.
When the user answers that the series is shared nowhere, as for one client project's meetings on
24.11.2026, the memory says so, and a meeting of that series ends at the project's copy, which
keeps it as context: no PDF, no draft, and the reply asks nothing about a share.

Litteroi tells no one else in
the call that it records, and the PDF's title page says the meeting was recorded, so the reply
says that the user posts it only when the attendees are fine with that. The reply names the
channel and the thread in words, and gives the PDF's `file://` address in a `text` block of its
own, which the user copies into Firefox's address bar to read it, and a step to attach it in
Slack's own upload dialog from Downloads > litteroi, never a Finder command.

## The glossary

`~/Litteroi/sanasto.txt` holds terms and names as they should be written, one per line: people
first, then organisations, then product, tool and technical terms. It grows as meetings are
finished: in step 5, add every name the user confirmed, every term or name Claude corrected in
`korjattu.md` that is not a guess marked `[?]`, and every term an answer spells out for it,
each in its group and only when the file does not have it yet. The reply names what was added.
