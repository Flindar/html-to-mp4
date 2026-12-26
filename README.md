# html-to-mp4

Turns a web page into a video, one exact frame at a time. It uses the Chrome or Edge you already have plus ffmpeg. No Node, no Puppeteer.

## Try it

```powershell
.\render.ps1 -Page demo.html -Out demo.mp4 -Seconds 3
```

Your page needs two things: `window.render(t)`, which draws the moment `t` in seconds, and `window.READY = true` when it has loaded.

Look at a few moments before the full render:

```powershell
.\render.ps1 -Page demo.html -Out check.jpg -Check "0,1,2,2.9"
```

- `-Workers 6`: several browser windows at once
- `-Audio sound.wav`: adds sound
- `-Width 1080 -Height 1440 -Fps 30`

Runs in Windows PowerShell 5.1.

## Prompts

`PROMPTS.md` has the four prompts I start a character video with.

If Windows says that running scripts is disabled, start it like this:

```powershell
powershell -ExecutionPolicy Bypass -File render.ps1 -Page demo.html -Out demo.mp4 -Seconds 3
```

## The set

Start here: [character-starter](https://github.com/Flindar/character-starter), a simple viking and a plague doctor, one command to a finished video

1. [blender-shapes](https://github.com/Flindar/blender-shapes): build a detailed object from Python
2. [blender-hand](https://github.com/Flindar/blender-hand): a realistic hand that holds something
3. [impact-fx](https://github.com/Flindar/impact-fx): ice, shockwave, sparks and lightning
4. [mouse-orbit](https://github.com/Flindar/mouse-orbit): turn any model like a person with a mouse
5. [parallel-render](https://github.com/Flindar/parallel-render): render with several Blender processes, stop and resume
6. [studio-hud](https://github.com/Flindar/studio-hud): put it inside a 3D editor panel
7. [hit-sounds](https://github.com/Flindar/hit-sounds): make the sound
8. [html-to-mp4](https://github.com/Flindar/html-to-mp4): turn the page into a video

This is a cleaned up, simplified version of the code behind the character videos on [@8Flindar8](https://x.com/8Flindar8). It was written with Claude. The full characters from the videos are not included.

MIT license.
