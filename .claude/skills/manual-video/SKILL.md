---
name: manual-video
description: Make a user-manual walk-through video of the LIGOWSKY app (motion graphics built in code with Remotion from real simulator screens) in three cuts, landscape, vertical and landscape with voice-over. Use on the Mac when asked for a "user manual video", "walk-through video", "how-to video", "tutorial video" or "explainer" of a part of the app, or to change the existing one (a caption, a zoom, a step, the voice). Needs a Mac with Xcode, Node and Google Chrome.
---

# User-manual video

One program (the manual-video folder, kept outside this repository on the owner's Mac; ask the owner where it is)
draws every frame; the videos are renders of it. No AI-generated footage, no
screen that is not from the app. The first video made this way (one round with "12 Seconds", 11 Dec 2026) is the
model: read that folder's `README.md` and `src/Walkthrough.tsx` before starting.

## What to take from the request

| Input | Default when the user does not say |
|---|---|
| Topic (what the video teaches) | none: ask |
| Must show / leave out | the steps of that flow as the app's code has them |
| Cuts | all three: landscape 1920×1080 silent, vertical 1080×1920 silent, landscape with voice-over |
| Length | about 90 seconds |
| Language, appearance | English, light mode |
| Sample data | demo mode's own (shooter "Yugan"), range "Kongunadu (KRC)" |
| Voice | the Mac's "Samantha" voice (`say`), or files the owner records |
| Music | none |

**Plan first.** Give the storyboard (scene, time, caption) and the decisions above, and build only after the owner
says yes. Ask open questions one at a time, in plain words.

## Steps

1. **Read the app's code for the flow** (the screen in `Packages/TrapApp/Sources/TrapApp/`). Every button name,
   caption and order of steps must match it. Olympic Trap facts and the range flow are in `CLAUDE.md`; do not restate
   them from memory.
2. **Capture the screens.** Build and run on an iPhone simulator with the launch arguments `-demo -uitest` (sample
   rounds; the timer answers each tap on 12 Seconds with shots shown as 0.462 s and 0.884 s). Set the status bar
   (`xcrun simctl status_bar <id> override --time "9:41" --batteryState discharging --batteryLevel 100`) and clear
   it at the end. Save each state with `sh shot.sh <name>` from the manual-video folder (edit the simulator id in it).
   - Look at every capture before the next tap: a tap sent during a screen change is lost.
   - Menus and pop-ups show only in `simctl` screenshots, not in the simulator tool's own screenshot.
   - A state shorter than a second (for example "listening" after the tap) comes from
     `xcrun simctl io <id> recordVideo`, then `npx remotion ffmpeg -i <file> -r 10 <folder>/f%03d.png`.
   - A system permission prompt in the simulator: choose the most private answer (Don't Allow).
   - Nothing is written to the real store in demo mode; do not change app code for the video.
3. **Write the timeline.** For a new topic add a new walkthrough file beside `src/Walkthrough.tsx` and a
   composition in `src/Root.tsx`; keep the existing video working. Per step: which screen shows from which frame
   (`shots`), camera keyframes (`cam`: scale and vertical focus), taps and highlight boxes in screen points
   (402 × 874 for the iPhone 18 Pro), the caption (`Copy`), and a graphic only where it explains something the
   screen does not. 30 frames a second; a screen changes about 6 frames after its tap.
4. **Design.** Colours and fonts come from `src/theme.ts` (the light values of `BWColor.swift`, Inter and Bebas
   Neue) and the logo from `public/brand/`. No other colours or fonts.
5. **Vertical cut.** The same timeline with `vertical: true` (`src/layout.ts`): captions in the top block, the phone
   below. Check that the longest caption block does not reach the phone.
6. **Voice-over.** One or two sentences per step, shorter than the caption. Record each with
   `say -v Samantha -r 172 -o public/voice/<nn-name>.wav --data-format=LEI16@48000 "<text>"`, read its length with
   `afinfo`, and make sure it ends before the next line starts (`lines` in `src/Root.tsx`). Say plainly that it is a
   computer voice.
7. **Render.** `npm run render` in the manual-video folder (it uses the installed Google Chrome, see
   `remotion.config.ts`; the browser Remotion downloads does not start on macOS 26). Run it in the background.
8. **Check.** Before the full render, `npx remotion still src/index.ts <Composition> <file> --frame=<n> --scale=0.5`
   for at least one frame per step, in both shapes, and look at each: nothing overlapping, cut off or hidden, the
   highlight on the right button. After the render: size, length, and for the voice cut that there is sound in
   every step.
9. **Deliver.** Copy the files to the owner's video folder as `<n> - <title> (<cut>).mp4` and send them. Report what was
   checked and what was not (you cannot hear the voice or watch the video play), and list anything shown that is
   not the round being demonstrated (for example a finished demo round standing in for 25 recorded targets).

## Changing an existing video

The owner gives: which video (1, 2, 3 or all), where (a time or a step), what (caption, screen, zoom, tap,
highlight, graphic, voice line, duration) and the change. Find the frame as seconds × 30, less the frames before
the walkthrough starts (345 in the first video). Edit, re-render the stills around it, then render all cuts that
share the change.

## Do not

- Do not change anything under `Packages/`, `LIGOWSKY/` or `ligowsky_flutter/` for a video.
- Do not show a screen, a number or a button that the app does not have.
- Do not add a network service for voice, music or footage without the owner's decision.
- Do not commit or push; the video program and the videos are kept out of git.
