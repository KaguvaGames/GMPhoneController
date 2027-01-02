# GMPhoneController

Phones as controllers for GameMaker games on a PC or TV. The game shows a QR code, players scan it, and their phone's browser becomes
the controller. There is nothing to install, and no server or account: the game itself serves the page to phones on the same network.

```gml
phonecontroller_start({ game_name: "Space Race", on_join: player_joined });      // Create

x += phonecontroller_axis_x(player, "move") * 4;                                 // Step, like a gamepad
if (phonecontroller_button_check_pressed(player, "a")) jump();

phonecontroller_draw_qr(20, 20, 240);                                            // Draw GUI
```

- **Controls** described in GML: buttons, sticks, d-pads, touchpads, text entry, drawing pads, private hands of cards, labels and
  pictures. Or a page of your own.
- **Up to 64 phones**, each with its own layout, name and colour, that can change at any moment.
- **Phones come and go**: joining late, and coming back to the same place by itself after the phone locks, loses the Wi-Fi or reloads.
- **Both ways**: vibration, short messages, pictures from sprites, and any message of your own.
- **Careful by default**: local network only, a join code, limits on size and speed, and nothing on the disk can be downloaded.
- **Pretend phones** to try and test a game without any phone.

| | |
|---|---|
| [docs/GUIDE.md](docs/GUIDE.md) | How to use it, with the limits of phones and networks |
| [docs/API.md](docs/API.md) | Every function |
| [docs/TESTING.md](docs/TESTING.md) | What was tested, what wasn't, and what to try on real phones |

## When to use it

**A good choice for:**

- Party games on a computer or TV for up to 64 phones, with nothing for players to install and no server.
- Games where each player needs a private screen: cards in the hand, drawing or typing.

**Better with something else:**

- Quick action for a few players at one computer: normal gamepads with GameMaker's gamepad functions need no Wi-Fi.
- Web games: a browser can't host the phones, so use an online server instead.
- Tilt controls: phones block the motion sensor on its plain web page. For tilt in a phone game, use GMSensors.

## Know this first

A phone opens the game over plain HTTP, and browsers keep some features for HTTPS pages. So, in a normal home setup:

- **No tilt sensor and no keeping the screen awake**, on any phone.
- **No vibration on iPhones**, ever. Android phones vibrate.
- Windows asks once whether to let the game through its firewall, and the player has to say yes.
- Phone and game need the same network. Guest Wi-Fi often keeps devices apart.

The [guide](docs/GUIDE.md#what-phones-can-and-cant-do-on-this-page) has the whole table, and how to use HTTPS.

## Adding it to a game

Copy into your project (or make a local package of it):

| What | |
|---|---|
| Extension `GMPhoneController` | the small native part |
| Extensions `GMuWebSockets` and `ExtensionCore` | the web server, from GMuWebSockets |
| Scripts `GMPhoneController_server`, `GMPhoneController_API`, `GMuWebSockets_API`, `ExtensionCore_api` | |
| Script `GMPhoneController_sim` | only for pretend phones |
| Included files `phonecontroller/` | the page: 4 files |
| Script `GMQRCode` | only for the QR code. Any other maker can be plugged in, see [the guide](docs/GUIDE.md#showing-the-qr-code) |

## Platforms

The game runs on Windows, macOS and Linux (x64). The controller page works in any current phone browser: Safari, Chrome, Edge, Samsung
Internet, Firefox.

Android, for a TV box, and iOS are built or prepared but have never been run, see [docs/TESTING.md](docs/TESTING.md). HTML5 games can't host phones: a browser
can't be a server, and `phonecontroller_start` returns `Unsupported`.

## The demo

`source/GMPhoneController_gml`: a party of three quick games for 2 to 8 players, with bots to fill in.

- **Sumo**: a stick and a button; push the others off the ring.
- **Lone card**: a private hand; the highest card that nobody else played wins.
- **Doodle**: everybody draws on the phone, and then votes.

Three more pages show what phones can do, with pretend phones that join through the real server (buttons in the lobby, or the keys
`1` to `3`): **Ice**, penguins that slide with a stick and a button; **Aquarium**, where every drawing starts to swim; and **Sixty-four
phones**, one bird for each. Use a pretend phone with the mouse, or join with a real one.

Phones tap "ready" to start. Keys: `B` adds a bot, `T` opens the test room with every control (left and right change the page), `F11` full
screen, `ESC` quits. To play with a mouse, open the address in a browser of the same PC.

## Building

Only the native part needs building, and its libraries are in the repo. It has no dependencies besides the system's.

| | |
|---|---|
| `bash tools/extgen.sh` | after changing `spec.gmidl` (runs extgen on a Mac) |
| `tools/windows/build.ps1` | Windows DLL |
| `bash tools/mac/build.sh` | macOS and iOS |
| `bash tools/linux/build.sh` | Linux |
| `tools/windows/android.ps1 -Ndk <folder>` | Android |
| `python tools/make_demo_project.py` | the demo's `.yyp` and `.yy` files, and a fresh copy of GMQRCode |
| `python tools/make_api_docs.py` | `docs/API.md` |

## Support

GMPhoneController is free, also in games that you sell (see the licence). If it helps your game, you can support Kaguva
on Ko-fi: https://ko-fi.com/kaguva. Tips pay for new extensions and test devices. They are never required.

## Licences

GMPhoneController: free to use, also in games you sell. Your game's credits must say "Uses GMPhoneController by Kaguva". See [LICENSE](LICENSE).
The demo and the libraries it uses bring their own:

| | |
|---|---|
| GMuWebSockets | uWebSockets and uSockets: Apache 2.0. libuv (Windows): MIT. **A game that ships it has to include those licences** |
| GMQRCode (a copy in the demo) | MIT |
| Noto Sans Bold (the demo's font) | [SIL Open Font License 1.1](docs/licenses/NotoSans-OFL.txt) |

"QR Code" is a registered trademark of DENSO WAVE INCORPORATED.
