#!/usr/bin/env python3
"""Hear each marked line of a meeting's korjattu.md again, or check that every mark is asked.

  python3 -I relisten.py ~/Litteroi/<meeting>          re-transcribe the marked lines
  python3 -I relisten.py --check ~/Litteroi/<meeting>  list marks no question covers,
                                                       and questions out of time order

A marked line holds [?] or [epäselvä], or has the speaker Epäselvä. Its clip runs from the
first to the last word of the Whisper lines that start in its second, a second either side,
and is cut from mic.caf and, when it has sound, call.caf. The clips of each track go into
one file with 3 s of silence between them, so the model loads once per track. The clips stay
out of ~/.claude and are deleted afterwards; the hearings go to the meeting's uudelleen.txt.
"""
import json
import os
import re
import shutil
import subprocess
import sys

CLI = os.path.expanduser('~/Applications/Litteroi.app/Contents/MacOS/litteroi-cli')
WORK = os.path.expanduser('~/Downloads/litteroi-test-audio/results')
LINE = re.compile(r'^\[(\d\d):(\d\d):(\d\d)\] \*\*(.+?):\*\* (.*)$')
MARK = re.compile(r'\[(?:\?|epäselvä|unclear)\]')
UNCLEAR_SPEAKERS = {'Epäselvä', 'Unclear'}
GAP = 3.0


def marked_lines(meeting):
    lines = []
    for raw in open(os.path.join(meeting, 'korjattu.md'), encoding='utf-8'):
        m = LINE.match(raw.rstrip('\n'))
        if not m:
            continue
        h, mi, s, speaker, text = m.groups()
        marks = len(MARK.findall(text)) + (speaker in UNCLEAR_SPEAKERS)
        if marks:
            lines.append((f'{h}:{mi}:{s}', int(h) * 3600 + int(mi) * 60 + int(s), speaker, text, marks))
    return lines


def check(meeting):
    path = os.path.join(meeting, 'kysymykset.md')
    asked = {}
    if os.path.exists(path):
        for q in open(path, encoding='utf-8'):
            m = re.match(r'^\d+\. .*?(\d\d:\d\d:\d\d)', q)
            if m:
                asked[m.group(1)] = asked.get(m.group(1), 0) + 1
    missing = [(t, sp, text, n - asked.get(t, 0)) for t, _, sp, text, n in marked_lines(meeting)
               if n > asked.get(t, 0)]
    for t, sp, text, n in missing:
        print(f'{t} {sp}: {n} kysymättä: {text[:150]}')
    print(f'{sum(m[3] for m in missing)} merkkiä ilman kysymystä')
    late = []
    if os.path.exists(path):
        blocks = re.split(r'\n(?=\d+\. )', open(path, encoding='utf-8').read())
        times = [(b.split('.', 1)[0], min(int(h) * 3600 + int(mi) * 60 + int(s) for h, mi, s in found))
                 for b in blocks if (found := re.findall(r'(\d\d):(\d\d):(\d\d)', b))]
        late = [(n, t) for (_, before), (n, t) in zip(times, times[1:]) if t < before]
        for n, t in late:
            print(f'kysymys {n} ({t // 3600:02d}:{t // 60 % 60:02d}:{t % 60:02d}) on ajassa edellistään aiempi')
    return 1 if missing or late else 0


def has_sound(track):
    out = subprocess.run(['ffmpeg', '-v', 'info', '-i', track, '-af', 'volumedetect', '-f', 'null', '-'],
                         capture_output=True, text=True).stderr
    m = re.search(r'max_volume: (-?[\d.]+) dB', out)
    return bool(m) and float(m.group(1)) > -50


def relisten(meeting):
    meeting = os.path.abspath(meeting)
    utts = json.load(open(os.path.join(meeting, 'transcript.json')))['utterances']
    lines = marked_lines(meeting)
    clips = []
    for t, sec, speaker, text, _ in lines:
        here = [u for u in utts if int(u['start']) == sec]
        whisper = ' | '.join(f"{u['speaker']}: {u['text']}" for u in here)
        spans = [(w['start'], w['end']) for u in here for w in u.get('words', [])] \
            or [(u['start'], u['end']) for u in here]
        a = min((s for s, _ in spans), default=sec) - 1.0
        b = max((e for _, e in spans), default=sec + 3) + 1.0
        clips.append((t, speaker, text, whisper, max(a, 0.0), b))
    tracks = [n for n in ('mic', 'call') if os.path.exists(os.path.join(meeting, f'{n}.caf'))]
    tracks = [n for n in tracks if n == 'mic' or has_sound(os.path.join(meeting, f'{n}.caf'))]
    work = os.path.join(WORK, 'relisten-' + os.path.basename(meeting))
    heard = {}
    for track in tracks:
        tdir = os.path.join(work, track)
        os.makedirs(tdir, exist_ok=True)
        silence = os.path.join(tdir, 'silence.wav')
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'lavfi', '-i', 'anullsrc=r=16000:cl=mono',
                        '-t', str(GAP), silence], check=True)
        offsets, parts, pos = [], [], 0.0
        for i, (t, _, _, _, a, b) in enumerate(clips):
            f = os.path.join(tdir, f'c{i:03d}.wav')
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-ss', str(a), '-to', str(b), '-i',
                            os.path.join(meeting, f'{track}.caf'), '-ar', '16000', '-ac', '1', f], check=True)
            offsets.append((pos, pos + b - a))
            parts += [f, silence]
            pos += b - a + GAP
        listing = os.path.join(tdir, 'list.txt')
        with open(listing, 'w') as fh:
            fh.writelines(f"file '{p}'\n" for p in parts)
        joined = os.path.join(tdir, 'clips.wav')
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'concat', '-safe', '0', '-i', listing,
                        '-c', 'copy', joined], check=True)
        out = os.path.join(work, f'out-{track}')
        os.makedirs(out, exist_ok=True)
        subprocess.run([CLI, 'transcribe', joined, '--output', out], check=True,
                       stdout=subprocess.DEVNULL)
        words = [w for u in json.load(open(os.path.join(out, 'transcript.json')))['utterances']
                 for w in u.get('words', [])]
        for i, (a, b) in enumerate(offsets):
            heard.setdefault(i, {})[track] = ' '.join(w['text'] for w in words if a - 0.3 <= w['start'] < b + 0.3)
        shutil.rmtree(tdir)
    report = []
    for i, (t, speaker, text, whisper, _, _) in enumerate(clips):
        report.append(f'[{t}] {speaker}: {text}\n  ensin: {whisper}')
        for track in tracks:
            report.append(f'  {track}: {heard.get(i, {}).get(track, "")}')
    text = '\n'.join(report) + '\n'
    open(os.path.join(meeting, 'uudelleen.txt'), 'w', encoding='utf-8').write(text)
    print(text, end='')


if __name__ == '__main__':
    args = sys.argv[1:]
    if args[:1] == ['--check']:
        sys.exit(check(os.path.expanduser(args[1])))
    relisten(os.path.expanduser(args[0]))
