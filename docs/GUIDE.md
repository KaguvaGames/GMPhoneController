# GMPhoneController guide

Every function with its parameters: [API.md](API.md). This guide is about how to use them.

- [A first game](#a-first-game)
- [Showing the QR code](#showing-the-qr-code)
- [Players](#players)
- [Reading input](#reading-input)
- [Layouts](#layouts)
- [Texts, drawings and cards](#texts-drawings-and-cards)
- [Messages, vibration and pictures](#messages-vibration-and-pictures)
- [Lost phones](#lost-phones)
- [A page of your own](#a-page-of-your-own)
- [What phones can and can't do on this page](#what-phones-can-and-cant-do-on-this-page)
- [Networks and firewalls](#networks-and-firewalls)
- [Security](#security)
- [HTTPS](#https)
- [Trying a game without phones](#trying-a-game-without-phones)
- [How it works inside](#how-it-works-inside)

## A first game

```gml
// Create
phonecontroller_start({
    game_name: "Space Race",
    max_players: 4,
    layout: phonecontroller_layout_gamepad(["JUMP", "FIRE"]),
    on_join:  function(_player) { instance_create_layer(100 + _player * 80, 100, "Instances", obj_ship, { player: _player }); },
    on_leave: function(_player) { with (obj_ship) if (player == _player) instance_destroy(); }
});

// obj_ship, Step
x += phonecontroller_axis_x(player, "move") * 4;
if (phonecontroller_button_check_pressed(player, "a")) vspeed = -8;

// Draw GUI
phonecontroller_draw_qr(20, 20, 240);

// Clean Up
phonecontroller_stop();
```

`phonecontroller_start` returns 0 (`PhoneControllerError.Ok`) or a negative error, and `phonecontroller_last_error()` says why
in words. A wrong setting is an error at once, so a typing mistake does not go unnoticed.

**Whose `self`?** GameMaker binds a function to where it is written. Written straight inside the settings struct, as above, its
`self` is that struct, not your instance. To use your instance's variables, make the function first and pass it:

```gml
joined = function(_player) { count += 1; };      // Create: self is this instance
phonecontroller_start({ on_join: joined });
```

## Showing the QR code

The QR code must hold `phonecontroller_get_url()`, for example `http://192.168.1.20:8321/KWRT`. This library does not make QR
codes itself: plug in a maker once, and `phonecontroller_draw_qr(x, y, size)` draws the code, its white border included, and
makes a new one whenever the address changes.

With GMQRCode in the project (the demo's `phone_make_qr`):

```gml
phonecontroller_set_qr(function(_url)
{
    var _code = qrcode_create(_url), _rows = [];
    if (_code == undefined) return undefined;
    for (var _y = 0; _y < _code.size; _y++) for (var _x = 0; _x < _code.size; _x++) _rows[_y][_x] = qrcode_get_module(_code, _x, _y);
    return _rows;
});
```

Any other maker works: return a square array of rows (`true` = dark) or a sprite. Without a maker, the box shows the address and
the code as text, and everything else works the same.

Always show the address and the code as text too (`phonecontroller_get_short_address()`, `phonecontroller_get_code()`): some
cameras don't read QR codes, and a friend across the room can type them.

Keep the code at least a sixth of the screen's height, or it can't be read from a sofa.

## Players

A player is a slot: 0, 1, 2... like a gamepad slot. `phonecontroller_get_players()` gives the ones in use.

Keep what your game knows about a player in its `data` struct. It is empty for a new player and is still there when a lost phone
comes back:

```gml
on_join: function(_player) { phonecontroller_get_player(_player).data = { points: 0, team: _player mod 2 }; }
```

Names are typed by players. Draw them with a font that has their letters (the demo's font covers Latin, Greek and Cyrillic);
GameMaker draws nothing, or a box, for letters a font doesn't have. Names are at most `name_length` characters, without control
characters.

Colours come from the `colors` setting, one per slot; `phonecontroller_set_color` changes one. On the phone, `color: "player"`
in a layout means "this player's colour".

Closing the door: `phonecontroller_set_join_open(false)` when the match starts. Players who are in can still come back.

## Reading input

The names and the meaning are those of GameMaker's gamepad functions. Read them in Step.

| Control | `button_check` (and `_pressed`, `_released`) | `axis_x`, `axis_y` |
|---|---|---|
| button | held | 0 |
| stick | no | -1 to 1, 0 in a small dead zone |
| dpad | any direction; also `<id>_up`, `<id>_down`, `<id>_left`, `<id>_right` | -1, 0 or 1 |
| touchpad | a finger is on it | 0 to 1; stays where the finger left it |
| tilt | no | -1 to 1 at 45 degrees. HTTPS pages only |

- `pressed` and `released` are true for exactly one frame, the same one for every object.
- A tap shorter than a frame still gives one frame of `pressed`, then one of `released`. Two taps of the same button inside a
  single frame count as one.
- A control that doesn't exist in this player's layout reads as not pressed and 0. That is not an error, since layouts change.
- When a layout changes, when a control is disabled or when a phone is lost, held buttons are released and sticks go to 0.
- `PHONECONTROLLER_ALL` as the player asks whether anybody is pressing a button.

## Layouts

A layout is a struct. Positions and sizes are percentages of the phone's screen, so one layout fits every phone.

```gml
phonecontroller_set_layout(_player, {
    orientation: "landscape",
    title: "Round 2",
    controls: [
        { type: "stick",  id: "move", x: 2,  y: 5,  w: 42, h: 90 },
        { type: "button", id: "fire", x: 70, y: 20, w: 26, h: 60, text: "FIRE", color: c_red, shape: "round" }
    ]
});
```

| Layout field | |
|---|---|
| `controls` | array of controls, up to 64 |
| `orientation` | `"landscape"`: on an upright phone the whole layout is turned a quarter, so it works even with rotation locked. `"portrait"` or nothing: as the phone is held |
| `title` | small text in the bar at the top |
| `bar` | `false` hides that bar (the player's name and the menu: full screen, change name, leave) |
| `background` | colour |
| `tilt` | `true`, or an id: reads the tilt sensor as `"tilt"`, or as that id |
| `page` | a page of your own, shown under the controls |

Every control has `type`, `id` (letters, digits, `_` and `-`; unique in the layout), `x`, `y`, `w`, `h`, and can have `color`,
`text_color`, `visible` and `enabled`. Colours are GameMaker colours, `"#rrggbb"`, or `"player"`.

| Type | Its own fields |
|---|---|
| `button` | `text`, `image`, `shape: "round"`, `size` (of the text, in percent of the screen's short side) |
| `stick` | `fixed: true` keeps it in the middle of its box; otherwise it starts where the thumb lands |
| `dpad`, `touchpad` | |
| `label` | `text`, `align` (`"left"`, `"right"`), `size` |
| `image` | `image` |
| `text` | `prompt`, `max` (40), `value` (what it starts with), `lines: true` (several lines), `keep: false` (empties after sending) |
| `draw` | `colors`, `width` (0.015 of the paper's width), `paper` (colour), `aspect` (width / height, 1), `done: false` (no Done button) |
| `hand` | `cards`, `pick` (how many at once; 0 = only look), `button` (the text of the Play button) |

Text is made as large as its control allows. A thumb that lands just beside a button still presses it, and can slide from one
button to the next.

Ready-made ones, to use or to change first: `phonecontroller_layout_gamepad`, `_buzzer`, `_choices`, `_text`, `_drawing`, `_hand` and
`_message`.

Changing layouts:

- `phonecontroller_set_layout(player, layout)` for one phone, or `PHONECONTROLLER_ALL` for everybody, including whoever joins later.
  Sending the same layout again does nothing, so calling it every frame is wasteful but harmless.
- `phonecontroller_set_control(player, id, { enabled: false })` changes one control and leaves the rest alone, fingers included.
- A new question with the same controls: pass `true` as the third argument of `set_layout`, so texts and drawings start empty.

The phone's words (Join, Send, Undo...) can be translated: `strings: { join: "Entrar", send: "Enviar" }`. The whole list is at the
top of `datafiles/phonecontroller/controller.js`.

## Texts, drawings and cards

**Text**: `on_text(player, control, text)` when the player taps Send; `phonecontroller_get_text` later.

**Drawings**: `on_drawing(player, control, drawing)` when they tap Done. `phonecontroller_get_drawing` gives the same struct from the first
moment and it fills up while they draw, so the TV can show it live. `phonecontroller_draw_drawing` draws it in a box. The struct is
yours: a new layout starts another one. A drawing is up to 20,000 points; what comes after that is ignored.

**Cards**: `on_cards(player, control, ids)`. Only that player's phone receives the hand. The library checks that the cards played are
really in the hand, are enabled, aren't repeated and aren't too many, so your game can trust them. It does not take them out of
the hand: do that with `phonecontroller_set_control(player, "hand", { cards: the_rest })`.

## Messages, vibration and pictures

- `phonecontroller_vibrate(player, 80)` or `[on, off, on...]` in milliseconds.
- `phonecontroller_show_message(player, "Your turn!")`: a note over the controls for a few seconds.
- `phonecontroller_serve_sprite("ace.png", spr_cards, 0)`, then `image: "ace.png"` in a button, card or image. Also
  `phonecontroller_serve_file` for included files and `phonecontroller_serve_text`. Call them after `phonecontroller_start`, outside Draw.
  Keep pictures small: every phone downloads them over the Wi-Fi.

## Lost phones

A phone that locks, or walks out of the Wi-Fi, stops answering without saying goodbye. After `timeout` seconds of silence (5) the
game calls `on_disconnect`. The slot waits `reconnect_time` seconds (120; 0 = for ever) with its name, colour, `data`, layout, text and
drawing, and then `on_leave` frees it.

The page comes back by itself when the phone is unlocked, also after a reload, and lands in the same slot: `on_reconnect`. There's
nothing to program, but decide what your game does meanwhile. The demo plays on, and doesn't wait for lost phones when it waits
for "everybody". A quiz may want to pause instead.

If your game stops for a while (loading a level), phones aren't dropped for it: the silence only counts while the game runs.

The page cannot stop a phone from locking itself on plain HTTP, see below. A player who is touching the screen is safe; one who only
watches the TV for a minute will find the phone locked, and back in the game a moment after unlocking it.

## A page of your own

When the built-in controls aren't enough, write a page. Include it in the project, serve it and show it:

```gml
phonecontroller_serve_file("wheel.html", "demo_wheel.html");
phonecontroller_set_layout(PHONECONTROLLER_ALL, { page: "wheel.html" });
```

```html
<script src="/phonecontroller.js"></script>
<script>
  PhoneController.send("wheel", 42);                          // the game: on_message(player, "wheel", 42)
  PhoneController.on("message", (name, data) => { ... });     // the game: phonecontroller_send(player, name, data)
</script>
```

`PhoneController` also has `player` ({ index, name, color }), `vibrate(ms)`, `button(id, down)`, `stick(id, x, y)` and the rest that the built-in
controls use, for ids that are in the layout. The page shares the controller's connection, so joining and coming back are already
solved. `datafiles/demo_wheel.html` is a complete example. Whatever arrives in `on_message` was written by somebody's phone: check it
before using it.

Your page may only load things served by the game; there's no internet in it.

## What phones can and can't do on this page

A phone opens the game as `http://192.168...`, a page without HTTPS. Browsers keep some features for HTTPS:

| | Plain HTTP (the normal case) | HTTPS |
|---|---|---|
| Buttons, sticks, several fingers, text, drawing, cards | yes | yes |
| Vibration, Android (Chrome, Edge, Samsung, Firefox varies) | yes, after the first touch | yes |
| Vibration, iPhone and iPad | **no**: Safari has no vibration, and every iPhone browser is Safari inside | no |
| Tilt (accelerometer, gyroscope) | **no** | yes; iPhones and newer Android browsers want one tap first, and the page asks for it |
| Keeping the screen on | **no** | yes |
| Camera, microphone | **no** | not used by this library |
| Full screen | Android: yes, from the menu. iPhone: no | the same |
| Coming back after the phone was locked | yes | yes |

Use `phonecontroller_get_player(i).can_vibrate` and `.can_tilt`, and never make the game depend on either: show a flash as well as a
vibration, and offer a stick where you'd like tilt.

Latency over a home Wi-Fi is usually one to three frames. `phonecontroller_get_player(i).latency` measures it. It's fine for party games
and most action games, not for a fighting game's one-frame links.

## Networks and firewalls

- Phone and game must be on the same network. Guest networks, and many in hotels, schools and offices, keep devices apart: the page
  never loads there. A phone's own hotspot works, with the PC connected to it.
- **Windows asks, the first time, whether to let the game through the firewall.** The player must allow it, for public networks too
  if that's how their Wi-Fi is set. If they said no, phones load for ever. Say so in your lobby ("Page doesn't open? Allow the game in
  Windows Firewall"). An installer can add the rule for them.
- macOS asks the same if its firewall is on, and recent versions ask for access to the local network.
- The port is 8321, or the next free one up to 8330. It only shows up in the address.
- With several networks (cable, Wi-Fi, VPN, virtual machines) the library picks the one most likely to be the home network. If it guesses
  wrong, show `phonecontroller_get_adapters()` as a choice and call `phonecontroller_set_address`.
- If the address changes while playing, `on_url` is called and `phonecontroller_draw_qr` draws the new one.

## Security

On by default:

- **Local network only.** A request from any other address is refused (`local_only`). The library never opens a router port.
- **A join code**, new every time, inside the QR. After 10 wrong codes an address waits a minute.
- **Other web sites can't talk to the game** through somebody's browser: the page's origin and the host name are checked.
- **Only named files.** The four files of the page and what you pass to `phonecontroller_serve_*` are kept in memory. A path in a request
  never reaches the disk.
- **Limits per phone**: 16 KB a message, 120 messages and 64 KB a second with room for bursts, 300 page requests then 60 a second.
  Faster than that, the phone is disconnected. What a phone sends is checked against its layout before your game sees it.
- Who a player is depends on a random 128-bit number made by the phone and never shown to others.

What it doesn't do: plain HTTP isn't encrypted, so somebody on the same Wi-Fi with the right tools can see what a phone sends, the
"private" cards included. Don't ask for passwords or personal data.

`local_only: false` lets any address in. You only need it for a server on the internet; then use HTTPS too.

## HTTPS

Phones only trust an HTTPS page with a certificate for a real host name, which a game on a home PC doesn't have. If tilt is essential,
put a web server with a certificate in front of the game (nginx, Caddy, a tunnel) that passes everything, `/ws` included, to the
game's port, and tell the library what phones must open:

```gml
phonecontroller_start({ url: "https://play.example.com", allowed_hosts: ["play.example.com"] });
```

The proxy must keep the `Host` header. If it runs on the same machine, phones count as local (127.0.0.1), so the proxy decides who gets in,
and the limits per address are shared by everybody behind it.

## Trying a game without phones

- **Pretend phones** inside the game: `phonecontroller_sim_create({ name: "Bot" })` joins through the real network code and has methods for
  every control. The demo's bots are made of them (key B in the lobby).
- **The browser of the same PC**: open the address with a mouse. Add `?phone=2`, `?phone=3`... to be several players in one browser, and use
  the browser's device mode for a phone's size and touch.
- The demo's test room (key T) shows every control and what the game reads.

## How it works inside

GMuWebSockets serves the page and the WebSocket on one port, on its own thread. The page sends only changes, at most about 60 small messages a second:
`i3;a=1;move=530,-200`, where 3 is the layout's number, so input for a layout that's gone is ignored. Everything else is JSON.

Messages arrive as callbacks between frames. The library keeps presses until the start of the next frame, then turns them into that frame's input, so
every object sees the same and nothing is lost.

Once a second the game pings each phone. That measures the latency and finds lost phones.

The small native part, the GMPhoneController extension, does three things GML can't: list the machine's network addresses, check that a port is free, and give
secure random numbers.
