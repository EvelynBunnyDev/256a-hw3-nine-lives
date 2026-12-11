# nine lives: a sequencer for cats who rave

Music 256A (CCRMA, Stanford) · HW3 "Interactive AudioVisual Music Sequencer" · Evelyn Song

A windowsill in Hong Kong at night. Each cat is a track, and the paw prints on the floor in front of it are its 16 steps. Its eyes light up only while it's making sound. Finding the nine hidden "lives" wakes more cats and tricks, until the moon fills, the night drops, and everyone falls asleep at dawn.

## run

```
chuck main.ck                 # play
chuck main.ck:auto            # watch a scripted ~2 min performance
chuck main.ck:auto:shots      # ...and save screenshots into shots/
chuck main.ck:auto:rec        # ...and record the audio to nine-lives-take-99.wav
chuck main.ck:auto:kowloon    # play the second set (any file in sets/)
chuck main.ck:auto:jingle     # jingle bells (public domain), controls turned live
chuck main.ck:auto:film:<set> # also save every frame; tools/frames2mp4.swift makes the mp4
```

Requires ChucK **1.5.5+** with ChuGL. Tested with chuck 1.5.5.6 on macOS (CoreAudio). Every sound is synthesized: there are no samples, and you don't need to install any chugins beyond the ones that ship with ChucK (Bitcrusher).

## play

The full user manual is `manual.html` (also on the project page). Press **h** in the app for the short version.

- **Steps:** click a paw to toggle it, drag to paint, scroll to change its value (higher paw = more), right-click to clear.
- **Cats:**
  - click closed eyes to wake a cat
  - click an awake cat to hear it
  - scroll on an awake cat to change its voice (sleigh bells, glockenspiel, music box)
  - hold on a cat to make biscuits (deeper sidechain pump)
- **Tricks:**
  - hold **L** for the laser pointer (x = filter; let go = pounce)
  - double-click the sky for zoomies
  - type **meow**
  - click the plant on the sill for catnip
- **Tempo:** scroll on the moon, or press up/down.
- **Keys:**
  - **space** play/pause
  - **s** / **o** save/load `nine-lives.txt`
  - **r** record a wav
  - **[** / **]** phrase length, 1 to 4 bars
  - **p** screenshot
  - **f** fullscreen
  - **d** dawn
  - **n** new night
  - **tab** wake everyone (grader shortcut)

## files

| file | what |
|---|---|
| `main.ck` | entry point: wiring, Input, Autopilot, screenshots, frame loop |
| `clock.ck` | Clock, the only source of musical time (32nd-note ticks) |
| `sequencer.ck` | Night (shared state), Track, Sequencer, save/load |
| `instruments.ck` | Harmony plus every voice: Kick, Hat, Clap, Bass, SuperSaw, Mew, Chip, Rhodes, Purr |
| `mixer.ck` | sidechain pump, laser LPF, catnip Bitcrusher, NRev, limiter, WvOut |
| `cat.ck` · `floor.ck` · `world.ck` | everything you see |
| `lives.ck` | LifeManager: the nine lives and the acts (night / break / drop / dawn) |
| `util.ck` | colors, mesh makers, springs |
| `sets/` | saved nights: `nine-lives.txt` (the video set), `kowloon.txt` (the second set) |

## nine-lives.txt

This is the file **s** writes and **o** reads. It's plain text with one line per cat and 16 integers per line; 0 is a rest. A cell's value means:

- **drums:** velocity 1 to 4
- **bass / mew / old:** scale degree 1 to 8 above the current chord
- **chords:** voicing 1 to 4 (stab / held / octave stab / swell)
- **chip:** arp shape 1 to 4

The last line lists which cats are awake.
