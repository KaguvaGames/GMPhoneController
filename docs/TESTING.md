# Testing

## The game's own test

The demo tests itself with pretend phones (`GMPhoneController_sim`) that connect through the real server and WebSocket: joining, codes, wrong
and forbidden requests, limits, every control, layouts, texts, drawings, cards, lost and returning phones, 64 phones at once, the whole
party from the lobby to the podium, and the test room. It also checks the QR code on the screen pixel by pixel.

It starts with the environment variable `GMPHONE_AUTOTEST=1`, or the argument `-phone_autotest`, and writes `gmphone_autotest_log.txt` and a
picture of each screen in the save folder.

| | |
|---|---|
| Windows, logged in | `tools/windows/run_windows.ps1` (from SSH: `run_task.ps1`) |
| macOS | `bash tools/mac/run_mac.sh` |
| Linux | any Linux build, started with `GMPHONE_AUTOTEST=1` |

## The controller page

`tools/web/test_page.mjs` opens the page in a headless Edge with a phone's size and touch, against a running game, and asks the game what
arrived. It needs Node and nothing else.

```powershell
powershell -File tools\windows\run_windows.ps1 -Serve -Seconds 1200      # the game, controlled by the test
node tools/web/test_page.mjs http://<the game's address>:8321 <folder for the pictures>
```

With `http://127.0.0.1:8321` the browser treats the page as a secure one, so tilt and staying awake are tested too.

## Results, 2026-12-12

| Where | Result |
|---|---|
| Windows 11, 2 January 2027 | 289 pass, 0 fail |
| macOS (Apple silicon), 2 January 2027 | 289 pass, 0 fail |
| Ubuntu 24.04 x64, a virtual machine, 2 January 2027 | 289 pass, 0 fail |
| The page over a real home network: game on one PC, headless Edge on another, plain HTTP | 64 pass, 0 fail |
| The page as a secure one (tilt, staying awake) | 64 pass, 0 fail |

Five checks are new since the runs with 284: the three new pages with their pretend phones, and the shaders.

64 pretend phones sending sticks and buttons, with their own work in the same process: 60 fps on the Mac, 34 fps on a PC that was busy with other work. No
tap was lost.

**Not tested:**

- **Any real phone**, so also: Safari on an iPhone, Samsung Internet, Firefox, and scanning the QR code with a camera. What the docs say about them
  comes from how those browsers are documented.
- The Windows firewall question (the test machines had already allowed GameMaker's runner).
- The game on Android (libraries built, never loaded) and iOS (framework built, never run). Neither has been exported.
- A page served through an HTTPS proxy.
- Phones joining a game on Linux over a network: the virtual machine can only be reached from itself.

## What to try with real phones

Nothing here has ever been opened on a real phone. Allow ten minutes, with one iPhone and one Android:

1. Start the demo on Windows, say yes to the firewall question, and scan the code with the phone's camera. Does it open and join?
2. Press `T` for the test room and go through its pages. Two thumbs at once: stick and button. Quick taps. Slide a thumb from A to B.
3. Text: does the keyboard cover anything? Emoji, accents and autocorrect.
4. Draw with fast strokes. The page must not scroll, zoom, select text or open a menu on a long press.
5. iPhone: swipe in from the left edge and up from the bottom while playing. Does the page stay?
6. Vibration (`V`): the Android vibrates; the iPhone can't.
7. Lock the phone for ten seconds, unlock it: back in the same place without touching anything? Then for three minutes: the place has been
   freed, and it should join again as a new player.
8. Turn the Wi-Fi off and on. Reload the page. Answer a call.
9. Turn the phone while playing, also with its rotation locked.
10. Four people and four phones: play a whole party. Does it feel immediate?
