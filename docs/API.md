# GMPhoneController API

Written by `tools/make_api_docs.py` from the comments in the scripts; edit those, not this file.

## GMPhoneController_server

The library. Needs the GMPhoneController and GMuWebSockets extensions.

### phonecontroller_start

`phonecontroller_start(settings = {})`

Starts serving controllers. Every setting is optional: `game_name` (the page's title), `max_players` (8; up to 64), `layout` (what a new player's phone shows; the default is a gamepad), `port` (8321; the next free one is used when it is taken), `port_tries` (10), `address` ("" = the most likely address of this machine), `url` ("" = made from the address and port; set it behind an HTTPS proxy), `code` ("auto" = 4 new random letters, "" = no code), `ask_name` (true), `name_length` (16), `allow_rename` (true), `colors` (an array of colours, one per slot), `reconnect_time` (120: seconds a slot waits for a lost phone; 0 = forever), `timeout` (5: seconds of silence before a phone counts as lost), `local_only` (true: only phones on the local network), `allowed_hosts` ([]: host names the page may be opened with, besides addresses), `listen_on` ("" = every network; "127.0.0.1" = this machine only), `background` and `accent` (page colours), `strings` (struct: the page's texts, to translate them). Callbacks: `on_join(player)`, `on_leave(player)`, `on_disconnect(player)`, `on_reconnect(player)`, `on_rename(player, name)`, `on_message(player, name, data)`, `on_text(player, control, text)`, `on_cards(player, control, card_ids)`, `on_drawing(player, control, drawing)` (when they tap Done), `on_url(url)` (the address changed: show the new one).

- `[settings]` (Struct)

Returns `Real` PhoneControllerError.Ok, or a negative PhoneControllerError (see phonecontroller_last_error)

### phonecontroller_stop

`phonecontroller_stop()`

Stops serving: the phones say that the game has ended and every slot is free. Callbacks are not called. Files added with phonecontroller_serve_* are forgotten.

Returns `Real` PhoneControllerError

### phonecontroller_is_running

`phonecontroller_is_running()`

Returns `Bool`

### phonecontroller_last_error

`phonecontroller_last_error()`

Why the last call failed, as text ("" when it worked).

Returns `String`

### phonecontroller_get_url

`phonecontroller_get_url()`

What phones must open, with the join code in it: "http://192.168.1.20:8321/KWRT". Put this in the QR code. "" when not running or when this machine has no network.

Returns `String`

### phonecontroller_get_short_address

`phonecontroller_get_short_address()`

The address to show as text, for players who type it ("192.168.1.20:8321"). Show the code beside it.

Returns `String`

### phonecontroller_get_code

`phonecontroller_get_code()`

The join code ("" = none).

Returns `String`

### phonecontroller_get_port

`phonecontroller_get_port()`

The port in use (0 when not running).

Returns `Real`

### phonecontroller_set_address

`phonecontroller_set_address(address)`

Picks the address phones open, when the machine has several and the guess was wrong. Get the choices from phonecontroller_get_adapters. "" = guess again.

- `address` (String)

Returns `Real` PhoneControllerError

### phonecontroller_new_code

`phonecontroller_new_code(code = undefined)`

Makes a new join code. Players who are in stay in; the old code (and a photo of the old QR) no longer works.

- `[code]` (String) your own: up to 8 capital letters or digits. "" = no code

Returns `Real` PhoneControllerError

### phonecontroller_set_join_open

`phonecontroller_set_join_open(open)`

Lets new players in, or not. Players who are already in can always come back.

- `open` (Bool)

Returns `Real` PhoneControllerError

### phonecontroller_set_qr

`phonecontroller_set_qr(maker)`

Plugs in a QR code maker: a function that takes the URL and returns a sprite, or a square matrix (an array of rows, true = dark). phonecontroller_draw_qr calls it once for every new URL. A sprite it returned is deleted when the URL changes.

- `maker` (Function)

### phonecontroller_draw_qr

`phonecontroller_draw_qr(x, y, size)`

Draws the QR code of the current URL on white, or a box that asks to type the address when there is no maker (phonecontroller_set_qr) or no network. Uses the current font for that text.

- `x` (Real)
- `y` (Real)
- `size` (Real) width and height, with the white border

### phonecontroller_player_exists

`phonecontroller_player_exists(player)`

Is there a player in this slot? Also true while their phone is lost and the slot waits for it.

- `player` (Real)

Returns `Bool`

### phonecontroller_is_connected

`phonecontroller_is_connected(player)`

Is there a player in this slot with their phone connected right now?

- `player` (Real)

Returns `Bool`

### phonecontroller_get_players

`phonecontroller_get_players()`

The slots in use, in order: [0, 1, 3].

Returns `Array<Real>`

### phonecontroller_player_count

`phonecontroller_player_count()`

How many slots are in use.

Returns `Real`

### phonecontroller_get_player

`phonecontroller_get_player(player)`

The player's struct, or undefined. Read: `index`, `name`, `color`, `connected`, `latency` (milliseconds there and back, frames included), `address`, `can_vibrate`, `can_tilt`, `joined_at`. Write: `data`, a struct for whatever your game keeps per player; it survives reconnections.

- `player` (Real)

Returns `Struct`

### phonecontroller_get_name

`phonecontroller_get_name(player)`

The player's name ("" when the slot is free). Players type it, so draw it with a font that has their letters.

- `player` (Real)

Returns `String`

### phonecontroller_set_name

`phonecontroller_set_name(player, name)`

- `player` (Real)
- `name` (String)

Returns `Real` PhoneControllerError

### phonecontroller_get_color

`phonecontroller_get_color(player)`

The player's colour (white when the slot is free).

- `player` (Real)

Returns `Real`

### phonecontroller_set_color

`phonecontroller_set_color(player, color)`

- `player` (Real)
- `color` (Real)

Returns `Real` PhoneControllerError

### phonecontroller_kick

`phonecontroller_kick(player, ban = false)`

Takes a player out and frees the slot. on_leave is called.

- `player` (Real)
- `[ban]` (Bool) true: that phone cannot join again until phonecontroller_stop

Returns `Real` PhoneControllerError

### phonecontroller_button_check

`phonecontroller_button_check(player, button)`

Is the button held? A d-pad with the id "dpad" also answers as "dpad_up", "dpad_down", "dpad_left" and "dpad_right", and a touchpad's id answers while a finger is on it. False for a player or control that does not exist.

- `player` (Real) a slot, or PHONECONTROLLER_ALL: anybody
- `button` (String) the control's id in the layout

Returns `Bool`

### phonecontroller_button_check_pressed

`phonecontroller_button_check_pressed(player, button)`

Did the button go down this frame? A tap so quick that it went down and up between two frames still counts.

- `player` (Real) a slot, or PHONECONTROLLER_ALL: anybody
- `button` (String)

Returns `Bool`

### phonecontroller_button_check_released

`phonecontroller_button_check_released(player, button)`

Did the button go up this frame? Also when the phone disconnects while it is held.

- `player` (Real) a slot, or PHONECONTROLLER_ALL: anybody
- `button` (String)

Returns `Bool`

### phonecontroller_axis_x

`phonecontroller_axis_x(player, control)`

Left to right of a stick (-1 to 1), a d-pad (-1, 0, 1), a touchpad (0 to 1) or the tilt sensor ("tilt", -1 to 1).

- `player` (Real)
- `control` (String) the control's id in the layout

Returns `Real`

### phonecontroller_axis_y

`phonecontroller_axis_y(player, control)`

Top to bottom of the same controls: down is positive, like on the screen.

- `player` (Real)
- `control` (String)

Returns `Real`

### phonecontroller_get_text

`phonecontroller_get_text(player, control)`

The last text the player sent from a text control ("" = nothing yet).

- `player` (Real)
- `control` (String)

Returns `String`

### phonecontroller_get_drawing

`phonecontroller_get_drawing(player, control)`

What the player has drawn so far on a drawing control, or undefined: a struct with `strokes` (array of { color, width, points: [x, y, x, y...] }, everything from 0 to 1 of the paper), `aspect` (width / height) and `done`. It is yours to keep: a new layout starts a new one.

- `player` (Real)
- `control` (String)

Returns `Struct`

### phonecontroller_draw_drawing

`phonecontroller_draw_drawing(drawing, x, y, width, height)`

Draws a drawing inside a box, keeping its proportions, without the paper. Long drawings are hundreds of shapes: when one does not change any more, draw it once on a surface.

- `drawing` (Struct) from phonecontroller_get_drawing or on_drawing
- `x` (Real)
- `y` (Real)
- `width` (Real)
- `height` (Real)

### phonecontroller_set_layout

`phonecontroller_set_layout(player, layout, restart = false)`

Shows a layout on a player's phone, or on every phone (PHONECONTROLLER_ALL: players who join later get it too). It is a struct: see the guide, or start from a phonecontroller_layout_* function. The layout is copied. Sending the same one again does nothing, and held buttons are let go when it changes.

- `player` (Real)
- `layout` (Struct)
- `[restart]` (Bool) true: send it even if it is the same, so that texts and drawings start empty again

Returns `Real` PhoneControllerError

### phonecontroller_set_control

`phonecontroller_set_control(player, control, changes)`

Changes some fields of one control on a phone without touching the rest of the layout, such as { enabled: false } or { text: "Wait", color: c_red }. For a hand of cards: { cards: [...] }. The id and the type cannot change.

- `player` (Real) a slot, or PHONECONTROLLER_ALL: every player whose layout has that control
- `control` (String)
- `changes` (Struct)

Returns `Real` PhoneControllerError

### phonecontroller_vibrate

`phonecontroller_vibrate(player, pattern)`

Vibrates the player's phone. Android browsers do it (Chrome, Edge, Samsung; the player must have touched the page once, and silent modes can block it). iPhones never do: this returns Unsupported for them.

- `player` (Real) a slot, or PHONECONTROLLER_ALL
- `pattern` (Real|Array<Real>) milliseconds, or [on, off, on, off...]. At most 10 parts of 2 seconds

Returns `Real` PhoneControllerError

### phonecontroller_show_message

`phonecontroller_show_message(player, text, seconds = 3)`

Shows a short message over the controls.

- `player` (Real) a slot, or PHONECONTROLLER_ALL
- `text` (String)
- `[seconds]` (Real)

Returns `Real` PhoneControllerError

### phonecontroller_send

`phonecontroller_send(player, name, data = undefined)`

Sends your own message to your own page (PhoneController.on("message", (name, data) => ...)). The built-in controls ignore it.

- `player` (Real) a slot, or PHONECONTROLLER_ALL
- `name` (String)
- `[data]` (Any) anything JSON can hold

Returns `Real` PhoneControllerError

### phonecontroller_serve_file

`phonecontroller_serve_file(name, file)`

Lets phones download one included file as "/files/<name>": use the name in a layout (image: "ace.png", page: "quiz.html"). Call it after phonecontroller_start. Phones can only get the files you name, never anything else on the disk.

- `name` (String) letters, digits, ".", "-" and "_"
- `file` (String) the included file ("cards/ace.png")

Returns `Real` PhoneControllerError

### phonecontroller_serve_text

`phonecontroller_serve_text(name, text)`

Lets phones download a text you made ("/files/<name>").

- `name` (String)
- `text` (String)

Returns `Real` PhoneControllerError

### phonecontroller_serve_sprite

`phonecontroller_serve_sprite(name, sprite, subimg = 0)`

Lets phones show one of the game's sprites: image: "<name>" in a layout. Call it outside Draw events.

- `name` (String) ends in ".png"
- `sprite` (Asset.GMSprite)
- `[subimg]` (Real)

Returns `Real` PhoneControllerError

### phonecontroller_layout_gamepad

`phonecontroller_layout_gamepad(labels = ["A", "B"], dpad = false)`

A stick on the left ("move") and one to four round buttons on the right ("a", "b", "x", "y"). Landscape.

- `[labels]` (Array<String>) the buttons' texts, one per button
- `[dpad]` (Bool) true: a d-pad ("dpad") instead of the stick

Returns `Struct`

### phonecontroller_layout_buzzer

`phonecontroller_layout_buzzer(text = "BUZZ!")`

One huge button ("buzz") in the player's colour.

- `[text]` (String)

Returns `Struct`

### phonecontroller_layout_choices

`phonecontroller_layout_choices(question, choices)`

A question and a list of big buttons: "choice0", "choice1"...

- `question` (String)
- `choices` (Array<String>) up to 12

Returns `Struct`

### phonecontroller_layout_text

`phonecontroller_layout_text(question, max = 40)`

A question and a box to write the answer in ("text"; see on_text).

- `question` (String)
- `[max]` (Real) longest answer, in characters

Returns `Struct`

### phonecontroller_layout_drawing

`phonecontroller_layout_drawing(task, colors = [ #1B1E28, #D63B3B, #2B6FD6, #2FA84F, #E8A21C])`

A sheet of paper to draw on ("draw"; see on_drawing), with a few colours.

- `task` (String) what to draw
- `[colors]` (Array<Constant.Color>)

Returns `Struct`

### phonecontroller_layout_hand

`phonecontroller_layout_hand(cards, title = "", pick = 1)`

A private hand of cards ("hand"; see on_cards). Only that player's phone gets them.

- `cards` (Array<Struct>) each one { id, text, note, color, text_color, image, enabled }
- `[title]` (String)
- `[pick]` (Real) how many cards are played at once (0 = only look)

Returns `Struct`

### phonecontroller_layout_message

`phonecontroller_layout_message(text)`

Only a text: "look at the TV", "wait for your turn".

- `text` (String)

Returns `Struct`

## GMPhoneController_sim

Pretend phones, to try a game without phones. Optional.

### phonecontroller_sim_create

`phonecontroller_sim_create(options = {})`

Opens a pretend phone and joins. What it gets from the game is in its fields; its methods do what fingers do.

- `[options]` (Struct) `name`, `code` (default: the game's), `id` (32 hex digits; the same id comes back as the same player), `port` (default: the game's), `headers` (extra request headers), `features` ({ vibrate, tilt })

Returns `Struct.PhoneControllerSim`

### struct PhoneControllerSim

`new PhoneControllerSim(options)`

A pretend phone. Fields: `state` ("connecting", "joined" or "closed"), `close_code`, `player`, `name`, `color`, `layout`, `layouts` (how many it got), `changes` (from phonecontroller_set_control), `vibrations`, `toasts`, `messages` ([name, data]), `frozen` (true: a locked phone, it stops answering).

- `options` (Struct) see phonecontroller_sim_create

### connect

`connect()`

Connects (again). Called by the constructor.

### raw

`raw(text)`

Sends any text as it is.

### press

`press(button)`

Holds a button down until release.

### release

`release(button)`

Lets go of a button.

### tap

`tap(button)`

Down and up in one message, quicker than a frame.

### stick

`stick(stick, x, y)`

Moves a stick and leaves it there.

- `stick` (String)
- `x` (Real) -1 to 1
- `y` (Real) -1 to 1

### dpad

`dpad(dpad, mask)`

1 up, 2 down, 4 left, 8 right, added.

### touch

`touch(pad, x, y, down = true)`

A finger on a touchpad, 0 to 1.

### write

`write(control, text)`

Types a text and taps Send.

### play

`play(control, cards)`

Plays cards of a hand: an array of their ids.

### draw_stroke

`draw_stroke(control, points, color = "#d63b3b", width = 0.02)`

One stroke: points from 0 to 1, [x, y, x, y...].

### draw_action

`draw_action(control, what)`

"undo", "clear" or "done".

### send

`send(name, data = undefined)`

A message of a page of your own: the game's on_message gets it.

### rename

`rename(name)`

Changes the player's name.

### leave

`leave()`

Leaves the game for good.

### drop

`drop()`

Loses the network without a word.

## GMPhoneController extension

The native part, in `GMPhoneController_API`. Its GML is written by extgen from `spec.gmidl`.

### phonecontroller_get_adapters

`phonecontroller_get_adapters()`

The machine's IPv4 addresses, the most likely home network first: to let the player choose one for `phonecontroller_set_address`.

Returns `Array<Struct.PhoneControllerAdapter>`: `address`, `name`, `kind` (PhoneControllerAdapterKind), `is_default` (the way to the internet goes through it) and `score` (what they are sorted by)

### phonecontroller_port_is_free

`phonecontroller_port_is_free(port)`

Whether nobody on this machine is listening on a TCP port.

Returns `Bool`

### phonecontroller_random_hex

`phonecontroller_random_hex(bytes)`

Random hex digits from the system's secure generator, two per byte.

Returns `String`

### enum PhoneControllerError

| Member | Value | |
|---|---|---|
| Ok | 0 |  |
| NotRunning | -1 |  |
| AlreadyRunning | -2 |  |
| InvalidArgument | -3 |  |
| InvalidPlayer | -4 |  |
| InvalidLayout | -5 |  |
| InvalidControl | -6 |  |
| ListenFailed | -7 |  |
| FilesMissing | -8 |  |
| NotConnected | -9 |  |
| Unsupported | -10 |  |

### enum PhoneControllerAdapterKind

| Member | Value | |
|---|---|---|
| Unknown | 0 |  |
| Ethernet | 1 |  |
| WiFi | 2 |  |
| Cellular | 3 |  |
| Virtual | 4 |  |
