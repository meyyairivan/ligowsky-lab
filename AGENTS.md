# AGENTS.md

Instructions for coding agents working in this repository (tools that read `AGENTS.md`; Claude Code reads
`CLAUDE.md`).

## Project rules

The rules of the project are in [CLAUDE.md](CLAUDE.md): what the app is, its architecture, the fourteen rules, how
to build and test, and the Android (Flutter) section. Read it first and follow it; nothing here replaces it.

## User-manual videos

A walk-through video of the app is made in code (Remotion), from real screens of the app in the iPhone simulator.
The video program is kept outside this repository, on the owner's Mac. The full method is in
[.claude/skills/manual-video/SKILL.md](.claude/skills/manual-video/SKILL.md); follow it step by step. In short:

1. Plan first: give a storyboard and build only after the owner says yes.
2. Read the app's code for the flow, so every button name and step is the app's.
3. Capture the screens in demo mode (`-demo -uitest`) with the video program's `shot.sh`.
4. Write the timeline: screens, camera moves, taps, highlight boxes, captions.
5. Render three cuts: landscape 1920×1080, vertical 1080×1920, landscape with voice-over.
6. Check still frames of every step, then deliver to the owner's video folder and say what was not checked.

No AI-generated footage, no screen the app does not have, no change to app code, no commit or push.

### The request to give

```text
Plan first, build only after I say yes.

Make a user-manual video for [what the video teaches] in the [iPhone / Android] app, following the manual-video method.

Deliver three files in my video folder:
1. Landscape 1920×1080, silent, captions only.
2. Vertical 1080×1920, silent.
3. Landscape with voice-over ([Mac built-in voice / I will record the voice myself]).

Details:
- Length: about [90 seconds].
- Language: [English].
- Appearance: [light / dark] mode.
- Sample data: [range name, shooter name, or "demo data"].
- Music: [none / file I will give].
- Must show: [things that must appear].
- Leave out: [things to skip].

Before you finish: check still frames from every step of each file, tell me what you could not check, and list
anything in the video that is not from a real screen. Do not commit anything.
```
