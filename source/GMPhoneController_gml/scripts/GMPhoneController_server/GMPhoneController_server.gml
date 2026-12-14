/// GMPhoneController_server: players scan a QR code and their phone's browser becomes their controller.
///
/// The game serves the controller page and talks to it over a WebSocket, both on one port, with the GMuWebSockets
/// extension. Nothing is installed on the phone and nothing goes through the internet: phone and game share a network.
///
/// Player slots are numbers from 0, like gamepad slots. A player keeps the slot when the phone locks or loses the Wi-Fi
/// for a while. Read the input in Step, like gamepad input: "pressed" and "released" last exactly one frame.

/// For `player`: every player at once
#macro PHONECONTROLLER_ALL (-1)
#macro PHONECONTROLLER_VERSION "1.0.0"
/// The version of the messages between the page and the game
#macro __PHONECONTROLLER_PROTOCOL 1
/// Longest message a phone may send, in bytes
#macro __PHONECONTROLLER_MAX_MESSAGE 16384

// =====================================================================================================================
// Start and stop
// =====================================================================================================================

/// @desc Starts serving controllers. Every setting is optional:
/// `game_name` (the page's title), `max_players` (8; up to 64), `layout` (what a new player's phone shows; the default is a
/// gamepad), `port` (8321; the next free one is used when it is taken), `port_tries` (10), `address` ("" = the most likely
/// address of this machine), `url` ("" = made from the address and port; set it behind an HTTPS proxy), `code` ("auto" = 4
/// new random letters, "" = no code), `ask_name` (true), `name_length` (16), `allow_rename` (true), `colors` (an array of
/// colours, one per slot), `reconnect_time` (120: seconds a slot waits for a lost phone; 0 = forever), `timeout` (5: seconds
/// of silence before a phone counts as lost), `local_only` (true: only phones on the local network), `allowed_hosts` ([]:
/// host names the page may be opened with, besides addresses), `listen_on` ("" = every network; "127.0.0.1" = this machine
/// only), `background` and `accent` (page colours), `strings` (struct: the page's texts, to translate them).
/// Callbacks: `on_join(player)`, `on_leave(player)`, `on_disconnect(player)`, `on_reconnect(player)`,
/// `on_rename(player, name)`, `on_message(player, name, data)`, `on_text(player, control, text)`,
/// `on_cards(player, control, card_ids)`, `on_drawing(player, control, drawing)` (when they tap Done), `on_url(url)` (the
/// address changed: show the new one).
/// @param {Struct} [_settings]
/// @returns {Real} PhoneControllerError.Ok, or a negative PhoneControllerError (see phonecontroller_last_error)
function phonecontroller_start(_settings = {})
{
    var _s = __phonecontroller();
    if (_s.running) return __phonecontroller_fail(PhoneControllerError.AlreadyRunning, "already running: call phonecontroller_stop first");
    if (os_browser != browser_not_a_browser || !extension_exists("GMuWebSockets") || !extension_exists("GMPhoneController"))
        return __phonecontroller_fail(PhoneControllerError.Unsupported, "this platform cannot host phone controllers");
    if (!is_struct(_settings)) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "settings must be a struct");

    var _c = __phonecontroller_defaults();
    var _names = struct_get_names(_settings);
    for (var _i = 0; _i < array_length(_names); _i++)
    {
        if (!struct_exists(_c, _names[_i])) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "unknown setting: " + _names[_i]);
        var _was = struct_get(_c, _names[_i]), _new = struct_get(_settings, _names[_i]);
        if ((is_string(_was) && !is_string(_new)) || (is_numeric(_was) && !is_numeric(_new)) || (is_array(_was) && !is_array(_new)))
            return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "wrong type for the setting " + _names[_i]);
        if (string_starts_with(_names[_i], "on_") && !is_callable(_new)) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, _names[_i] + " must be a function");
        struct_set(_c, _names[_i], _new);
    }
    if (_c.max_players < 1 || _c.max_players > 64) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "max_players must be 1 to 64");
    if (_c.port < 1 || _c.port > 65535) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "port must be 1 to 65535");
    _c.name_length = clamp(floor(_c.name_length), 1, 32);
    if (_c.code != "auto" && _c.code != __phonecontroller_clean_code(_c.code))
        return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "code must be up to 8 capital letters or digits");
    if (array_length(_c.colors) == 0) _c.colors = __phonecontroller_defaults().colors;
    if (_c.layout == undefined) _c.layout = phonecontroller_layout_gamepad();
    if (__phonecontroller_prepare_layout(_c.layout) == undefined) return PhoneControllerError.InvalidLayout;

    // the page itself: included files, kept in memory. Only these and what phonecontroller_serve_* adds can be downloaded
    var _core = [["index.html", "text/html; charset=utf-8"], ["controller.css", "text/css; charset=utf-8"],
                 ["controller.js", "text/javascript; charset=utf-8"], ["phonecontroller.js", "text/javascript; charset=utf-8"]];
    for (var _i = 0; _i < array_length(_core); _i++)
    {
        var _text = __phonecontroller_read_text("phonecontroller/" + _core[_i][0]);
        if (_text == undefined) return __phonecontroller_fail(PhoneControllerError.FilesMissing, "included file phonecontroller/" + _core[_i][0] + " is missing");
        struct_set(_s.core_files, _core[_i][0], { text: _text, mime: _core[_i][1] });
    }

    // listen. Two programs can share a port on some systems, so ask first whether anyone is there
    var _server = -1, _why = "";
    for (var _port = floor(_c.port); _port < _c.port + max(1, _c.port_tries) && _port < 65536 && _server < 0; _port++)
    {
        if (!phonecontroller_port_is_free(_port)) { _why = "port " + string(_port) + " is taken"; continue; }
        var _o = new UwsServerSettings();
        _o.port = _port;
        _o.host = _c.listen_on;
        _o.path = "/ws";
        _o.max_payload = __PHONECONTROLLER_MAX_MESSAGE;
        _o.idle_timeout = 60;
        _o.max_backpressure = 1048576;
        _o.max_body = 1024;
        _o.request_timeout = 10;
        _server = uws_server_listen(_o, __phonecontroller_on_open, __phonecontroller_on_message, __phonecontroller_on_close);
        if (_server < 0) _why = uws_last_error();
    }
    if (_server < 0) return __phonecontroller_fail(PhoneControllerError.ListenFailed, "could not listen: " + _why);
    uws_server_on_request(_server, __phonecontroller_on_request);

    _s.config = _c;
    _s.server = _server;
    _s.port = uws_server_get_port(_server);
    _s.session = phonecontroller_random_hex(8);
    _s.code = (_c.code == "auto") ? __phonecontroller_make_code() : _c.code;
    _s.join_open = true;
    _s.players = array_create(_c.max_players, undefined);
    _s.banned = {};
    _s.conns = ds_map_create();
    _s.guests = ds_map_create();
    _s.clock = 0;
    _s.last_tick = get_timer();
    _s.next_ping = 0;
    _s.next_look = 10;
    _s.ping_number = 0;
    _s.running = true;
    _s.address = "";
    __phonecontroller_find_address(_s);
    _s.url = phonecontroller_get_url();
    _s.ticker = time_source_create(time_source_global, 1, time_source_units_frames, __phonecontroller_tick, [], -1);
    time_source_start(_s.ticker);
    return __phonecontroller_ok();
}

/// @desc Stops serving: the phones say that the game has ended and every slot is free. Callbacks are not called. Files
/// added with phonecontroller_serve_* are forgotten.
/// @returns {Real} PhoneControllerError
function phonecontroller_stop()
{
    var _s = __phonecontroller();
    if (!_s.running) return __phonecontroller_not_running();
    for (var _k = ds_map_find_first(_s.conns); _k != undefined; _k = ds_map_find_next(_s.conns, _k)) uws_close(_k, 4010, "the game has ended");
    uws_server_close(_s.server);
    time_source_destroy(_s.ticker);
    ds_map_destroy(_s.conns);
    ds_map_destroy(_s.guests);
    _s.running = false;
    _s.server = -1;
    _s.players = [];
    var _files = struct_get_names(_s.files);
    for (var _i = 0; _i < array_length(_files); _i++) __phonecontroller_free_file(struct_get(_s.files, _files[_i]));
    _s.files = {};
    _s.qr_url = "?";
    return __phonecontroller_ok();
}

/// @returns {Bool}
function phonecontroller_is_running() { return __phonecontroller().running; }

/// @desc Why the last call failed, as text ("" when it worked).
/// @returns {String}
function phonecontroller_last_error() { return __phonecontroller().error; }

// =====================================================================================================================
// The address, the code and the QR
// =====================================================================================================================

/// @desc What phones must open, with the join code in it: "http://192.168.1.20:8321/KWRT". Put this in the QR code. "" when not
/// running or when this machine has no network.
/// @returns {String}
function phonecontroller_get_url()
{
    var _s = __phonecontroller();
    if (!_s.running) return "";
    if (_s.config.url != "") return _s.config.url + (string_ends_with(_s.config.url, "/") ? "" : "/") + _s.code;
    if (_s.address == "") return "";
    return "http://" + _s.address + ":" + string(_s.port) + "/" + _s.code;
}

/// @desc The address to show as text, for players who type it ("192.168.1.20:8321"). Show the code beside it.
/// @returns {String}
function phonecontroller_get_short_address()
{
    var _s = __phonecontroller();
    if (!_s.running) return "";
    if (_s.config.url != "") return string_replace(string_replace(_s.config.url, "https://", ""), "http://", "");
    return (_s.address == "") ? "" : _s.address + ":" + string(_s.port);
}

/// @desc The join code ("" = none).
/// @returns {String}
function phonecontroller_get_code() { return __phonecontroller().running ? __phonecontroller().code : ""; }

/// @desc The port in use (0 when not running).
/// @returns {Real}
function phonecontroller_get_port() { return __phonecontroller().running ? __phonecontroller().port : 0; }

/// @desc Picks the address phones open, when the machine has several and the guess was wrong. Get the choices from
/// phonecontroller_get_adapters. "" = guess again.
/// @param {String} _address
/// @returns {Real} PhoneControllerError
function phonecontroller_set_address(_address)
{
    var _s = __phonecontroller();
    if (!_s.running) return __phonecontroller_not_running();
    if (!is_string(_address)) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "address must be a string");
    _s.config.address = _address;
    __phonecontroller_find_address(_s);
    __phonecontroller_check_url(_s);
    return __phonecontroller_ok();
}

/// @desc Makes a new join code. Players who are in stay in; the old code (and a photo of the old QR) no longer works.
/// @param {String} [_code] your own: up to 8 capital letters or digits. "" = no code
/// @returns {Real} PhoneControllerError
function phonecontroller_new_code(_code = undefined)
{
    var _s = __phonecontroller();
    if (!_s.running) return __phonecontroller_not_running();
    if (_code == undefined) _code = __phonecontroller_make_code();
    else if (!is_string(_code) || _code != __phonecontroller_clean_code(_code)) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "code must be up to 8 capital letters or digits");
    _s.code = _code;
    __phonecontroller_check_url(_s);
    return __phonecontroller_ok();
}

/// @desc Lets new players in, or not. Players who are already in can always come back.
/// @param {Bool} _open
/// @returns {Real} PhoneControllerError
function phonecontroller_set_join_open(_open)
{
    var _s = __phonecontroller();
    if (!_s.running) return __phonecontroller_not_running();
    _s.join_open = bool(_open);
    return __phonecontroller_ok();
}

/// @desc Plugs in a QR code maker: a function that takes the URL and returns a sprite, or a square matrix (an array of rows,
/// true = dark). phonecontroller_draw_qr calls it once for every new URL. A sprite it returned is deleted when the URL changes.
/// @param {Function} _maker
function phonecontroller_set_qr(_maker)
{
    var _s = __phonecontroller();
    _s.qr_maker = _maker;
    _s.qr_url = "?";
}

/// @desc Draws the QR code of the current URL on white, or a box that asks to type the address when there is no maker
/// (phonecontroller_set_qr) or no network. Uses the current font for that text.
/// @param {Real} _x
/// @param {Real} _y
/// @param {Real} _size width and height, with the white border
function phonecontroller_draw_qr(_x, _y, _size)
{
    var _s = __phonecontroller(), _url = phonecontroller_get_url();
    if (_url != _s.qr_url)
    {
        if (is_handle(_s.qr) && sprite_exists(_s.qr)) sprite_delete(_s.qr);
        _s.qr = (_url != "" && _s.qr_maker != undefined) ? _s.qr_maker(_url) : undefined;
        _s.qr_url = _url;
    }
    var _col = draw_get_color(), _ha = draw_get_halign(), _va = draw_get_valign();
    draw_set_color(c_white);
    __phonecontroller_fill(_x, _y, _x + _size, _y + _size);
    draw_set_color(c_black);
    if (is_array(_s.qr) && array_length(_s.qr) > 0)
    {
        // four empty modules around it: scanners need them. Whole pixels, so that every module is the same size
        var _n = array_length(_s.qr), _cell = _size / (_n + 8);
        if (_cell >= 1) _cell = floor(_cell);
        var _left = _x + floor((_size - _cell * _n) / 2), _top = _y + floor((_size - _cell * _n) / 2);
        for (var _r = 0; _r < _n; _r++)
        {
            for (var _c = 0; _c < _n; _c++)
            {
                if (!_s.qr[_r][_c]) continue;
                var _run = _c;   // dark modules in a row: one rectangle
                while (_run + 1 < _n && _s.qr[_r][_run + 1]) _run++;
                __phonecontroller_fill(_left + _c * _cell, _top + _r * _cell, _left + (_run + 1) * _cell, _top + (_r + 1) * _cell);
                _c = _run;
            }
        }
    }
    else if (_s.qr != undefined && !is_array(_s.qr) && sprite_exists(_s.qr))
    {
        var _b = _size * 0.08;
        draw_sprite_stretched(_s.qr, 0, _x + _b, _y + _b, _size - _b * 2, _size - _b * 2);
    }
    else
    {
        draw_set_halign(fa_center);
        draw_set_valign(fa_middle);
        var _t = (_url == "") ? "No network" : "Open on your phone\n" + phonecontroller_get_short_address() + ((_s.code == "") ? "" : "\nCode " + _s.code);
        var _k = min(1, (_size - 16) / max(1, string_width(_t)));
        draw_text_transformed(_x + _size / 2, _y + _size / 2, _t, _k, _k, 0);
    }
    draw_set_color(_col);
    draw_set_halign(_ha);
    draw_set_valign(_va);
}

/// draw_rectangle covers one pixel more or less depending on the platform: that leaves gaps between the modules
/// @ignore
function __phonecontroller_fill(_x1, _y1, _x2, _y2)
{
    draw_primitive_begin(pr_trianglestrip);
    draw_vertex(_x1, _y1);
    draw_vertex(_x2, _y1);
    draw_vertex(_x1, _y2);
    draw_vertex(_x2, _y2);
    draw_primitive_end();
}

// =====================================================================================================================
// Players
// =====================================================================================================================

/// @desc Is there a player in this slot? Also true while their phone is lost and the slot waits for it.
/// @param {Real} _player
/// @returns {Bool}
function phonecontroller_player_exists(_player) { return __phonecontroller_player(_player) != undefined; }

/// @desc Is there a player in this slot with their phone connected right now?
/// @param {Real} _player
/// @returns {Bool}
function phonecontroller_is_connected(_player)
{
    var _p = __phonecontroller_player(_player);
    return _p != undefined && _p.connected;
}

/// @desc The slots in use, in order: [0, 1, 3].
/// @returns {Array<Real>}
function phonecontroller_get_players()
{
    var _all = __phonecontroller().players, _out = [];
    for (var _i = 0; _i < array_length(_all); _i++) if (_all[_i] != undefined) array_push(_out, _i);
    return _out;
}

/// @desc How many slots are in use.
/// @returns {Real}
function phonecontroller_player_count() { return array_length(phonecontroller_get_players()); }

/// @desc The player's struct, or undefined. Read: `index`, `name`, `color`, `connected`, `latency` (milliseconds there and back,
/// frames included), `address`, `can_vibrate`, `can_tilt`, `joined_at`. Write: `data`, a struct for whatever your game keeps
/// per player; it survives reconnections.
/// @param {Real} _player
/// @returns {Struct}
function phonecontroller_get_player(_player) { return __phonecontroller_player(_player); }

/// @desc The player's name ("" when the slot is free). Players type it, so draw it with a font that has their letters.
/// @param {Real} _player
/// @returns {String}
function phonecontroller_get_name(_player)
{
    var _p = __phonecontroller_player(_player);
    return (_p == undefined) ? "" : _p.name;
}

/// @param {Real} _player
/// @param {String} _name
/// @returns {Real} PhoneControllerError
function phonecontroller_set_name(_player, _name)
{
    var _p = __phonecontroller_player(_player);
    if (_p == undefined) return __phonecontroller_no_player(_player);
    _p.name = __phonecontroller_clean_text(_name, 64);
    __phonecontroller_tell_you(_p);
    return __phonecontroller_ok();
}

/// @desc The player's colour (white when the slot is free).
/// @param {Real} _player
/// @returns {Real}
function phonecontroller_get_color(_player)
{
    var _p = __phonecontroller_player(_player);
    return (_p == undefined) ? c_white : _p.color;
}

/// @param {Real} _player
/// @param {Real} _color
/// @returns {Real} PhoneControllerError
function phonecontroller_set_color(_player, _color)
{
    var _p = __phonecontroller_player(_player);
    if (_p == undefined) return __phonecontroller_no_player(_player);
    _p.color = _color;
    __phonecontroller_tell_you(_p);
    return __phonecontroller_ok();
}

/// @desc Takes a player out and frees the slot. on_leave is called.
/// @param {Real} _player
/// @param {Bool} [_ban] true: that phone cannot join again until phonecontroller_stop
/// @returns {Real} PhoneControllerError
function phonecontroller_kick(_player, _ban = false)
{
    var _s = __phonecontroller(), _p = __phonecontroller_player(_player);
    if (_p == undefined) return __phonecontroller_no_player(_player);
    if (_ban) struct_set(_s.banned, _p.token, true);
    __phonecontroller_drop_conn(_s, _p.connection, 4007, "kicked");
    __phonecontroller_remove(_s, _p);
    return __phonecontroller_ok();
}

// =====================================================================================================================
// Input: the same names and meaning as GameMaker's gamepad functions
// =====================================================================================================================

/// @desc Is the button held? A d-pad with the id "dpad" also answers as "dpad_up", "dpad_down", "dpad_left" and "dpad_right", and a
/// touchpad's id answers while a finger is on it. False for a player or control that does not exist.
/// @param {Real} _player a slot, or PHONECONTROLLER_ALL: anybody
/// @param {String} _button the control's id in the layout
/// @returns {Bool}
function phonecontroller_button_check(_player, _button) { return __phonecontroller_button(_player, _button, 0); }

/// @desc Did the button go down this frame? A tap so quick that it went down and up between two frames still counts.
/// @param {Real} _player a slot, or PHONECONTROLLER_ALL: anybody
/// @param {String} _button
/// @returns {Bool}
function phonecontroller_button_check_pressed(_player, _button) { return __phonecontroller_button(_player, _button, 1); }

/// @desc Did the button go up this frame? Also when the phone disconnects while it is held.
/// @param {Real} _player a slot, or PHONECONTROLLER_ALL: anybody
/// @param {String} _button
/// @returns {Bool}
function phonecontroller_button_check_released(_player, _button) { return __phonecontroller_button(_player, _button, 2); }

/// @desc Left to right of a stick (-1 to 1), a d-pad (-1, 0, 1), a touchpad (0 to 1) or the tilt sensor ("tilt", -1 to 1).
/// @param {Real} _player
/// @param {String} _control the control's id in the layout
/// @returns {Real}
function phonecontroller_axis_x(_player, _control)
{
    var _c = __phonecontroller_state(_player, _control);
    return (_c == undefined) ? 0 : _c.x;
}

/// @desc Top to bottom of the same controls: down is positive, like on the screen.
/// @param {Real} _player
/// @param {String} _control
/// @returns {Real}
function phonecontroller_axis_y(_player, _control)
{
    var _c = __phonecontroller_state(_player, _control);
    return (_c == undefined) ? 0 : _c.y;
}

/// @desc The last text the player sent from a text control ("" = nothing yet).
/// @param {Real} _player
/// @param {String} _control
/// @returns {String}
function phonecontroller_get_text(_player, _control)
{
    var _c = __phonecontroller_state(_player, _control);
    return (_c == undefined) ? "" : _c.text;
}

/// @desc What the player has drawn so far on a drawing control, or undefined: a struct with `strokes` (array of { color, width,
/// points: [x, y, x, y...] }, everything from 0 to 1 of the paper), `aspect` (width / height) and `done`. It is yours to keep: a
/// new layout starts a new one.
/// @param {Real} _player
/// @param {String} _control
/// @returns {Struct}
function phonecontroller_get_drawing(_player, _control)
{
    var _c = __phonecontroller_state(_player, _control);
    return (_c == undefined || _c.type != "draw") ? undefined : _c.drawing;
}

/// @desc Draws a drawing inside a box, keeping its proportions, without the paper. Long drawings are hundreds of shapes: when one
/// does not change any more, draw it once on a surface.
/// @param {Struct} _drawing from phonecontroller_get_drawing or on_drawing
/// @param {Real} _x
/// @param {Real} _y
/// @param {Real} _width
/// @param {Real} _height
function phonecontroller_draw_drawing(_drawing, _x, _y, _width, _height)
{
    if (!is_struct(_drawing)) return;
    var _w = min(_width, _height * _drawing.aspect), _h = _w / _drawing.aspect;
    _x += (_width - _w) / 2;
    _y += (_height - _h) / 2;
    var _col = draw_get_color();
    for (var _i = 0; _i < array_length(_drawing.strokes); _i++)
    {
        var _k = _drawing.strokes[_i], _p = _k.points, _t = max(1, _k.width * _w);
        draw_set_color(_k.color);
        var _x1 = _x + _p[0] * _w, _y1 = _y + _p[1] * _h;
        draw_circle(_x1, _y1, _t / 2, false);
        for (var _j = 2; _j < array_length(_p); _j += 2)
        {
            var _x2 = _x + _p[_j] * _w, _y2 = _y + _p[_j + 1] * _h;
            draw_line_width(_x1, _y1, _x2, _y2, _t);
            draw_circle(_x2, _y2, _t / 2, false);
            _x1 = _x2;
            _y1 = _y2;
        }
    }
    draw_set_color(_col);
}

// =====================================================================================================================
// To the phones
// =====================================================================================================================

/// @desc Shows a layout on a player's phone, or on every phone (PHONECONTROLLER_ALL: players who join later get it too). It is a
/// struct: see the guide, or start from a phonecontroller_layout_* function. The layout is copied. Sending the same one again
/// does nothing, and held buttons are let go when it changes.
/// @param {Real} _player
/// @param {Struct} _layout
/// @param {Bool} [_restart] true: send it even if it is the same, so that texts and drawings start empty again
/// @returns {Real} PhoneControllerError
function phonecontroller_set_layout(_player, _layout, _restart = false)
{
    var _s = __phonecontroller();
    if (!_s.running) return __phonecontroller_not_running();
    var _text = __phonecontroller_prepare_layout(_layout);
    if (_text == undefined) return PhoneControllerError.InvalidLayout;
    if (_player == PHONECONTROLLER_ALL)
    {
        _s.config.layout = json_parse(_text);
        for (var _i = 0; _i < array_length(_s.players); _i++) if (_s.players[_i] != undefined) __phonecontroller_give_layout(_s.players[_i], _text, _restart);
        return __phonecontroller_ok();
    }
    var _p = __phonecontroller_player(_player);
    if (_p == undefined) return __phonecontroller_no_player(_player);
    __phonecontroller_give_layout(_p, _text, _restart);
    return __phonecontroller_ok();
}

/// @desc Changes some fields of one control on a phone without touching the rest of the layout, such as { enabled: false } or
/// { text: "Wait", color: c_red }. For a hand of cards: { cards: [...] }. The id and the type cannot change.
/// @param {Real} _player a slot, or PHONECONTROLLER_ALL: every player whose layout has that control
/// @param {String} _control
/// @param {Struct} _changes
/// @returns {Real} PhoneControllerError
function phonecontroller_set_control(_player, _control, _changes)
{
    var _s = __phonecontroller();
    if (!_s.running) return __phonecontroller_not_running();
    if (!is_struct(_changes)) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "changes must be a struct");
    var _copy = {}, _names = struct_get_names(_changes), _found = false;
    for (var _i = 0; _i < array_length(_names); _i++) if (_names[_i] != "id" && _names[_i] != "type") struct_set(_copy, _names[_i], struct_get(_changes, _names[_i]));
    _copy = __phonecontroller_web_copy(_copy);

    var _from = (_player == PHONECONTROLLER_ALL) ? 0 : _player, _to = (_player == PHONECONTROLLER_ALL) ? array_length(_s.players) - 1 : _player;
    if (_player != PHONECONTROLLER_ALL && __phonecontroller_player(_player) == undefined) return __phonecontroller_no_player(_player);
    for (var _i = _from; _i <= _to; _i++)
    {
        var _c = __phonecontroller_state(_i, _control);
        if (_c == undefined || _c.def == undefined) continue;
        _found = true;
        // checked on a copy, so that a bad change leaves the control as it was
        var _def = json_parse(json_stringify(_c.def)), _keys = struct_get_names(_copy);
        for (var _j = 0; _j < array_length(_keys); _j++) struct_set(_def, _keys[_j], struct_get(_copy, _keys[_j]));
        var _bad = __phonecontroller_check_control(_def);
        if (_bad != "") return __phonecontroller_fail(PhoneControllerError.InvalidLayout, "control " + _control + ": " + _bad);
        for (var _j = 0; _j < array_length(_keys); _j++) struct_set(_c.def, _keys[_j], struct_get(_copy, _keys[_j]));
        if (!_c.usable()) _c.let_go();
        var _p = _s.players[_i];
        _p.layout_text = "";   // it is no longer the layout it was given
        __phonecontroller_send(_p, { t: "set", id: _control, c: _copy });
    }
    return _found ? __phonecontroller_ok() : __phonecontroller_fail(PhoneControllerError.InvalidControl, "no control " + string(_control));
}

/// @desc Vibrates the player's phone. Android browsers do it (Chrome, Edge, Samsung; the player must have touched the page
/// once, and silent modes can block it). iPhones never do: this returns Unsupported for them.
/// @param {Real} _player a slot, or PHONECONTROLLER_ALL
/// @param {Real|Array<Real>} _pattern milliseconds, or [on, off, on, off...]. At most 10 parts of 2 seconds
/// @returns {Real} PhoneControllerError
function phonecontroller_vibrate(_player, _pattern)
{
    if (!is_array(_pattern)) _pattern = [_pattern];
    var _list = [];
    for (var _i = 0; _i < min(10, array_length(_pattern)); _i++)
    {
        if (!is_numeric(_pattern[_i])) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "the pattern must be milliseconds");
        array_push(_list, clamp(round(_pattern[_i]), 0, 2000));
    }
    var _p = __phonecontroller_player(_player);
    if (_player != PHONECONTROLLER_ALL && _p != undefined && _p.connected && !_p.can_vibrate)
        return __phonecontroller_fail(PhoneControllerError.Unsupported, "this player's browser cannot vibrate");
    return __phonecontroller_send_to(_player, { t: "vib", p: _list });
}

/// @desc Shows a short message over the controls.
/// @param {Real} _player a slot, or PHONECONTROLLER_ALL
/// @param {String} _text
/// @param {Real} [_seconds]
/// @returns {Real} PhoneControllerError
function phonecontroller_show_message(_player, _text, _seconds = 3)
{
    return __phonecontroller_send_to(_player, { t: "toast", s: string(_text), d: _seconds });
}

/// @desc Sends your own message to your own page (PhoneController.on("message", (name, data) => ...)). The built-in controls
/// ignore it.
/// @param {Real} _player a slot, or PHONECONTROLLER_ALL
/// @param {String} _name
/// @param {Any} [_data] anything JSON can hold
/// @returns {Real} PhoneControllerError
function phonecontroller_send(_player, _name, _data = undefined)
{
    if (!is_string(_name)) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "the message name must be a string");
    return __phonecontroller_send_to(_player, { t: "msg", n: _name, d: _data });
}

// =====================================================================================================================
// Files for the page: pictures on buttons and cards, and pages of your own
// =====================================================================================================================

/// @desc Lets phones download one included file as "/files/<name>": use the name in a layout (image: "ace.png", page:
/// "quiz.html"). Call it after phonecontroller_start. Phones can only get the files you name, never anything else on the disk.
/// @param {String} _name letters, digits, ".", "-" and "_"
/// @param {String} _file the included file ("cards/ace.png")
/// @returns {Real} PhoneControllerError
function phonecontroller_serve_file(_name, _file)
{
    if (!__phonecontroller().running) return __phonecontroller_not_running();
    if (!__phonecontroller_good_file_name(_name)) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "bad file name: " + string(_name));
    if (!file_exists(_file)) return __phonecontroller_fail(PhoneControllerError.FilesMissing, "no such file: " + string(_file));
    var _b = buffer_load(_file);
    if (_b < 0) return __phonecontroller_fail(PhoneControllerError.FilesMissing, "could not read " + string(_file));
    __phonecontroller_put_file(_name, { buffer: _b, mime: __phonecontroller_mime(_name) });
    return __phonecontroller_ok();
}

/// @desc Lets phones download a text you made ("/files/<name>").
/// @param {String} _name
/// @param {String} _text
/// @returns {Real} PhoneControllerError
function phonecontroller_serve_text(_name, _text)
{
    if (!__phonecontroller().running) return __phonecontroller_not_running();
    if (!__phonecontroller_good_file_name(_name) || !is_string(_text)) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "bad file name or text: " + string(_name));
    __phonecontroller_put_file(_name, { text: _text, mime: __phonecontroller_mime(_name) });
    return __phonecontroller_ok();
}

/// @desc Lets phones show one of the game's sprites: image: "<name>" in a layout. Call it outside Draw events.
/// @param {String} _name ends in ".png"
/// @param {Asset.GMSprite} _sprite
/// @param {Real} [_subimg]
/// @returns {Real} PhoneControllerError
function phonecontroller_serve_sprite(_name, _sprite, _subimg = 0)
{
    if (!__phonecontroller().running) return __phonecontroller_not_running();
    if (!__phonecontroller_good_file_name(_name) || !string_ends_with(_name, ".png")) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "the name must end in .png: " + string(_name));
    if (!sprite_exists(_sprite)) return __phonecontroller_fail(PhoneControllerError.InvalidArgument, "no such sprite");
    var _file = game_save_id + "phonecontroller_sprite.png";
    sprite_save(_sprite, _subimg, _file);
    var _r = phonecontroller_serve_file(_name, _file);
    if (file_exists(_file)) file_delete(_file);
    return _r;
}

// =====================================================================================================================
// Ready-made layouts. They return plain structs: change whatever you like before using them
// =====================================================================================================================

/// @desc A stick on the left ("move") and one to four round buttons on the right ("a", "b", "x", "y"). Landscape.
/// @param {Array<String>} [_labels] the buttons' texts, one per button
/// @param {Bool} [_dpad] true: a d-pad ("dpad") instead of the stick
/// @returns {Struct}
function phonecontroller_layout_gamepad(_labels = ["A", "B"], _dpad = false)
{
    var _ids = ["a", "b", "x", "y"], _cols = [ #2FA84F, #D64545, #3B7DD8, #D9A520], _n = clamp(array_length(_labels), 1, 4);
    static _places = [[[66, 25, 28, 60]], [[76, 10, 22, 48], [54, 45, 22, 48]], [[78, 48, 20, 46], [56, 48, 20, 46], [67, 2, 20, 46]],
                      [[68, 62, 16, 36], [82, 32, 16, 36], [54, 32, 16, 36], [68, 2, 16, 36]]];
    var _controls = [_dpad ? { type: "dpad", id: "dpad", x: 5, y: 12, w: 36, h: 78 } : { type: "stick", id: "move", x: 2, y: 5, w: 42, h: 90 }];
    for (var _i = 0; _i < _n; _i++)
    {
        var _q = _places[_n - 1][_i];
        array_push(_controls, { type: "button", id: _ids[_i], shape: "round", text: _labels[_i], color: _cols[_i], x: _q[0], y: _q[1], w: _q[2], h: _q[3] });
    }
    return { orientation: "landscape", controls: _controls };
}

/// @desc One huge button ("buzz") in the player's colour.
/// @param {String} [_text]
/// @returns {Struct}
function phonecontroller_layout_buzzer(_text = "BUZZ!")
{
    return { controls: [{ type: "button", id: "buzz", shape: "round", text: _text, color: "player", x: 5, y: 5, w: 90, h: 90 }] };
}

/// @desc A question and a list of big buttons: "choice0", "choice1"...
/// @param {String} _question
/// @param {Array<String>} _choices up to 12
/// @returns {Struct}
function phonecontroller_layout_choices(_question, _choices)
{
    var _n = min(12, array_length(_choices)), _cols = (_n > 6) ? 2 : 1, _rows = ceil(_n / _cols), _h = 78 / max(1, _rows);
    var _controls = [{ type: "label", id: "question", text: _question, x: 4, y: 1, w: 92, h: 18 }];
    for (var _i = 0; _i < _n; _i++)
        array_push(_controls, { type: "button", id: "choice" + string(_i), text: _choices[_i], x: 4 + (_i mod _cols) * 47, y: 20 + (_i div _cols) * _h, w: (_cols == 2) ? 45 : 92, h: _h - 2.5 });
    return { orientation: "portrait", controls: _controls };
}

/// @desc A question and a box to write the answer in ("text"; see on_text).
/// @param {String} _question
/// @param {Real} [_max] longest answer, in characters
/// @returns {Struct}
function phonecontroller_layout_text(_question, _max = 40)
{
    return { orientation: "portrait", controls: [{ type: "label", id: "question", text: _question, x: 4, y: 6, w: 92, h: 30 },
                                                 { type: "text", id: "text", max: _max, x: 6, y: 40, w: 88, h: 22 }] };
}

/// @desc A sheet of paper to draw on ("draw"; see on_drawing), with a few colours.
/// @param {String} _task what to draw
/// @param {Array<Constant.Color>} [_colors]
/// @returns {Struct}
function phonecontroller_layout_drawing(_task, _colors = [ #1B1E28, #D63B3B, #2B6FD6, #2FA84F, #E8A21C])
{
    return { orientation: "portrait", controls: [{ type: "label", id: "question", text: _task, x: 4, y: 0, w: 92, h: 13 },
                                                 { type: "draw", id: "draw", colors: _colors, x: 3, y: 14, w: 94, h: 84 }] };
}

/// @desc A private hand of cards ("hand"; see on_cards). Only that player's phone gets them.
/// @param {Array<Struct>} _cards each one { id, text, note, color, text_color, image, enabled }
/// @param {String} [_title]
/// @param {Real} [_pick] how many cards are played at once (0 = only look)
/// @returns {Struct}
function phonecontroller_layout_hand(_cards, _title = "", _pick = 1)
{
    return { orientation: "landscape", controls: [{ type: "label", id: "question", text: _title, x: 4, y: 0, w: 92, h: 14 },
                                                  { type: "hand", id: "hand", cards: _cards, pick: _pick, x: 2, y: 15, w: 96, h: 83 }] };
}

/// @desc Only a text: "look at the TV", "wait for your turn".
/// @param {String} _text
/// @returns {Struct}
function phonecontroller_layout_message(_text)
{
    return { controls: [{ type: "label", id: "message", text: _text, x: 6, y: 10, w: 88, h: 80 }] };
}

// =====================================================================================================================
// Inside: state and small helpers
// =====================================================================================================================

/// @ignore
function __phonecontroller()
{
    static _state = { running: false, server: -1, port: 0, address: "", url: "", code: "", session: "", join_open: true, config: undefined, players: [],
                      banned: {}, conns: -1, guests: -1, core_files: {}, files: {}, ticker: undefined, clock: 0, last_tick: 0, next_ping: 0, next_look: 0,
                      ping_number: 0, error: "", qr_maker: undefined, qr: undefined, qr_url: "?" };
    return _state;
}

/// @ignore
function __phonecontroller_defaults()
{
    var _nothing = function() {};
    return { game_name: "Game", max_players: 8, layout: undefined, port: 8321, port_tries: 10, address: "", url: "", code: "auto", ask_name: true, name_length: 16,
             allow_rename: true, colors: [ #E6484F, #3D8BFF, #37B45A, #F2B01E, #A45DE8, #FF7A2F, #22B8C4, #F06BB2], reconnect_time: 120, timeout: 5, local_only: true,
             allowed_hosts: [], listen_on: "", background: #12141C, accent: #3D8BFF, strings: {}, on_join: _nothing, on_leave: _nothing, on_disconnect: _nothing,
             on_reconnect: _nothing, on_rename: _nothing, on_message: _nothing, on_text: _nothing, on_cards: _nothing, on_drawing: _nothing, on_url: _nothing };
}

/// @ignore
function __phonecontroller_fail(_code, _why) { __phonecontroller().error = _why; return _code; }
/// @ignore
function __phonecontroller_ok() { __phonecontroller().error = ""; return PhoneControllerError.Ok; }
/// @ignore
function __phonecontroller_not_running() { return __phonecontroller_fail(PhoneControllerError.NotRunning, "call phonecontroller_start first"); }
/// @ignore
function __phonecontroller_no_player(_player) { return __phonecontroller_fail(PhoneControllerError.InvalidPlayer, "no player " + string(_player)); }

/// @ignore
function __phonecontroller_player(_player)
{
    var _all = __phonecontroller().players;
    return (is_numeric(_player) && _player >= 0 && _player < array_length(_all)) ? _all[_player] : undefined;
}

/// One player. `data` is the game's; the rest is the library's
/// @ignore
function __PhoneControllerPlayer(_index, _token, _name, _color) constructor
{
    index = _index;
    name = _name;
    color = _color;
    connected = false;
    latency = 0;
    address = "";
    can_vibrate = false;
    can_tilt = false;
    joined_at = current_time;
    data = {};
    // inside
    token = _token;        // the phone's secret: whoever knows it is this player
    connection = -1;
    lost_at = 0;
    layout = undefined;
    layout_text = "";
    revision = 0;
    controls = {};
    list = [];
}

/// The state of one control on one phone. Presses wait here until the next frame, so that none is lost or read twice
/// @ignore
function __PhoneControllerControl(_type, _def) constructor
{
    type = _type;
    def = _def;
    x = 0;
    y = 0;
    text = "";
    drawing = undefined;
    down = false;
    pressed = false;
    released = false;
    raw = false;           // what the phone says now
    went_down = false;     // what happened since the last frame
    went_up = false;
    if (_type == "touchpad") { x = 0.5; y = 0.5; }
    if (_type == "draw") drawing = { strokes: [], aspect: _def[$ "aspect"] ?? 1, done: false, points: 0 };
    if (_type == "text") text = _def[$ "value"] ?? "";

    static set = function(_on)
    {
        if (_on == raw) return;
        raw = _on;
        if (_on) went_down = true; else went_up = true;
    };
    static tick = function()
    {
        pressed = false;
        released = false;
        if (down)
        {
            if (went_up || !raw) { down = false; released = true; went_up = false; }
        }
        else if (went_down)
        {
            down = true;
            pressed = true;
            went_down = false;
            if (raw) went_up = false;
        }
        else went_up = false;
    };
    static let_go = function()
    {
        set(false);
        if (type == "stick" || type == "tilt") { x = 0; y = 0; }
    };
    static usable = function()
    {
        return def == undefined || ((def[$ "enabled"] ?? true) && (def[$ "visible"] ?? true));
    };
}

/// The struct in a field, undefined when there is none. Names come from phones, and every struct also answers to "toString"
/// @ignore
function __phonecontroller_find(_struct, _name)
{
    var _v = struct_exists(_struct, _name) ? struct_get(_struct, _name) : undefined;
    return (is_struct(_v) && !is_callable(_v)) ? _v : undefined;
}

/// @ignore
function __phonecontroller_state(_player, _control)
{
    var _p = __phonecontroller_player(_player);
    return (_p == undefined || !is_string(_control)) ? undefined : __phonecontroller_find(_p.controls, _control);
}

/// @ignore
function __phonecontroller_button(_player, _button, _what)
{
    if (_player == PHONECONTROLLER_ALL)
    {
        var _n = array_length(__phonecontroller().players);
        for (var _i = 0; _i < _n; _i++) if (__phonecontroller_button(_i, _button, _what)) return true;
        return false;
    }
    var _c = __phonecontroller_state(_player, _button);
    if (_c == undefined) return false;
    switch (_what)
    {
        case 0: return _c.down;
        case 1: return _c.pressed;
    }
    return _c.released;
}

/// Every frame: turns what arrived into this frame's input, pings the phones and notices the lost ones
/// @ignore
function __phonecontroller_tick()
{
    var _s = __phonecontroller();
    if (!_s.running) return;
    var _now = get_timer();
    // this clock stops while the game is frozen (loading a level): the phones are not to blame for that silence
    _s.clock += min(0.1, (_now - _s.last_tick) / 1000000);
    _s.last_tick = _now;

    for (var _i = 0; _i < array_length(_s.players); _i++)
    {
        var _p = _s.players[_i];
        if (_p == undefined) continue;
        for (var _j = 0; _j < array_length(_p.list); _j++) _p.list[_j].tick();
        if (!_p.connected && _s.config.reconnect_time > 0 && _s.clock - _p.lost_at > _s.config.reconnect_time) __phonecontroller_remove(_s, _p);
        if (!_s.running) return;   // a callback stopped everything
    }

    if (_s.clock < _s.next_ping) return;
    _s.next_ping = _s.clock + 1;
    _s.ping_number++;
    var _late = [];
    for (var _k = ds_map_find_first(_s.conns); _k != undefined; _k = ds_map_find_next(_s.conns, _k))
    {
        var _c = _s.conns[? _k];
        if (_s.clock - _c.heard > max(2, _s.config.timeout)) { array_push(_late, _k); continue; }
        if (_c.player == undefined) continue;
        if (_c.ping_at == 0) { _c.ping_at = _now; _c.ping = _s.ping_number; }
        uws_send_text(_k, "k" + string(_s.ping_number));
    }
    for (var _i = 0; _i < array_length(_late); _i++)
    {
        __phonecontroller_drop_conn(_s, _late[_i], 0, "");
        if (!_s.running) return;
    }

    // guests who guessed wrong: forget them after a while
    var _old = [];
    for (var _k = ds_map_find_first(_s.guests); _k != undefined; _k = ds_map_find_next(_s.guests, _k)) if (_s.clock > _s.guests[? _k].until_time) array_push(_old, _k);
    for (var _i = 0; _i < array_length(_old); _i++) ds_map_delete(_s.guests, _old[_i]);

    // the Wi-Fi may come up, or change, after the start
    if (_s.clock > _s.next_look)
    {
        _s.next_look = _s.clock + 10;
        __phonecontroller_find_address(_s);
        __phonecontroller_check_url(_s);
    }
}

/// @ignore
function __phonecontroller_find_address(_s)
{
    if (_s.config.address != "") { _s.address = _s.config.address; return; }
    if (string_starts_with(_s.config.listen_on, "127.")) { _s.address = _s.config.listen_on; return; }
    var _list = phonecontroller_get_adapters();
    _s.address = (is_array(_list) && array_length(_list) > 0) ? _list[0].address : "";
}

/// @ignore
function __phonecontroller_check_url(_s)
{
    var _url = phonecontroller_get_url();
    if (_url == _s.url) return;
    _s.url = _url;
    _s.config.on_url(_url);
}

/// Four letters that cannot be confused with each other or with digits, from the system's secure random numbers (the game's
/// own random() stays untouched)
/// @ignore
function __phonecontroller_make_code()
{
    var _letters = "ACDEFHJKLMNPRTWXY", _hex = phonecontroller_random_hex(16), _out = "";
    for (var _i = 0; _i < 4; _i++)
    {
        var _v = 0;
        for (var _j = 0; _j < 6; _j++) _v = _v * 16 + string_pos(string_char_at(_hex, _i * 6 + _j + 1), "0123456789abcdef") - 1;
        _out += string_char_at(_letters, (_v mod string_length(_letters)) + 1);
    }
    return _out;
}

/// @ignore
function __phonecontroller_clean_code(_text) { return string_copy(string_lettersdigits(string_upper(_text)), 1, 8); }

/// One line of text without control characters
/// @ignore
function __phonecontroller_clean_text(_text, _max, _lines = false)
{
    _text = string(_text);
    var _out = "", _n = min(string_length(_text), _max);
    for (var _i = 1; _i <= _n; _i++)
    {
        var _o = string_ord_at(_text, _i);
        if (_o == 10 && _lines) _out += "\n";
        else if (_o >= 32 && _o != 127 && !(_o >= 0x202A && _o <= 0x202E) && !(_o >= 0x2066 && _o <= 0x2069)) _out += chr(_o);   // nor text-direction tricks
        else if (_o == 9 || _o == 10) _out += " ";
    }
    return _out;
}

/// A whole number from the phone: undefined when it is anything else
/// @ignore
function __phonecontroller_int(_text)
{
    var _d = string_digits(_text), _n = string_length(_text);
    if (_d == "" || _n > 6) return undefined;
    if (_d == _text) return real(_d);
    return ("-" + _d == _text) ? -real(_d) : undefined;
}

/// @ignore
function __phonecontroller_hex(_color)
{
    static _h = "0123456789abcdef";
    var _out = "#", _v = [color_get_red(_color), color_get_green(_color), color_get_blue(_color)];
    for (var _i = 0; _i < 3; _i++) _out += string_char_at(_h, (_v[_i] div 16) + 1) + string_char_at(_h, (_v[_i] mod 16) + 1);
    return _out;
}

/// "#rrggbb" to a GameMaker colour (black when it is anything else)
/// @ignore
function __phonecontroller_color(_text)
{
    if (!is_string(_text) || string_length(_text) != 7 || string_char_at(_text, 1) != "#") return c_black;
    var _v = [0, 0, 0], _low = string_lower(_text);
    for (var _i = 0; _i < 6; _i++)
    {
        var _d = string_pos(string_char_at(_low, _i + 2), "0123456789abcdef") - 1;
        if (_d < 0) return c_black;
        _v[_i div 2] = _v[_i div 2] * 16 + _d;
    }
    return make_color_rgb(_v[0], _v[1], _v[2]);
}

/// @ignore
function __phonecontroller_read_text(_file)
{
    if (!file_exists(_file)) return undefined;
    var _b = buffer_load(_file);
    if (_b < 0) return undefined;
    var _t = buffer_read(_b, buffer_text);
    buffer_delete(_b);
    return _t;
}

/// @ignore
function __phonecontroller_good_file_name(_name)
{
    if (!is_string(_name) || _name == "" || string_length(_name) > 64 || string_char_at(_name, 1) == ".") return false;
    static _ok = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-";
    for (var _i = 1; _i <= string_length(_name); _i++) if (string_pos(string_char_at(_name, _i), _ok) == 0) return false;
    return true;
}

/// @ignore
function __phonecontroller_mime(_name)
{
    static _types = { html: "text/html; charset=utf-8", css: "text/css; charset=utf-8", js: "text/javascript; charset=utf-8", json: "application/json", txt: "text/plain; charset=utf-8",
                      png: "image/png", jpg: "image/jpeg", jpeg: "image/jpeg", gif: "image/gif", webp: "image/webp", svg: "image/svg+xml", mp3: "audio/mpeg", ogg: "audio/ogg",
                      wav: "audio/wav", m4a: "audio/mp4", mp4: "video/mp4", webm: "video/webm", woff2: "font/woff2", ttf: "font/ttf" };
    return struct_get(_types, string_lower(string_delete(filename_ext(_name), 1, 1))) ?? "application/octet-stream";
}

/// @ignore
function __phonecontroller_free_file(_file) { if (struct_exists(_file, "buffer")) buffer_delete(_file.buffer); }

/// @ignore
function __phonecontroller_put_file(_name, _file)
{
    var _files = __phonecontroller().files;
    if (struct_exists(_files, _name)) __phonecontroller_free_file(struct_get(_files, _name));
    struct_set(_files, _name, _file);
}

// ---------------------------------------------------------------------------------------------------------------------
// Layouts
// ---------------------------------------------------------------------------------------------------------------------

/// A copy for the page: colours as "#rrggbb", card ids as text
/// @ignore
function __phonecontroller_web_copy(_v, _key = "")
{
    if (is_array(_v))
    {
        var _out = array_create(array_length(_v));
        for (var _i = 0; _i < array_length(_v); _i++) _out[_i] = __phonecontroller_web_copy(_v[_i], _key);
        return _out;
    }
    if (is_struct(_v))
    {
        var _out = {}, _names = struct_get_names(_v);
        for (var _i = 0; _i < array_length(_names); _i++)
        {
            var _f = struct_get(_v, _names[_i]);
            if (_f != undefined && !is_method(_f)) struct_set(_out, _names[_i], __phonecontroller_web_copy(_f, _names[_i]));
        }
        return _out;
    }
    switch (_key)
    {
        case "color": case "text_color": case "background": case "colors": case "paper": return is_numeric(_v) ? __phonecontroller_hex(_v) : _v;
        case "id": case "text": case "note": case "prompt": case "value": return is_string(_v) ? _v : string(_v);
    }
    return _v;
}

/// Checks a layout and returns it as the JSON text the phone gets (undefined: something is wrong, see last_error)
/// @ignore
function __phonecontroller_prepare_layout(_layout)
{
    if (!is_struct(_layout)) { __phonecontroller_fail(0, "a layout is a struct"); return undefined; }
    var _l = __phonecontroller_web_copy(_layout), _ids = {};
    _l[$ "controls"] ??= [];
    if (!is_array(_l.controls)) { __phonecontroller_fail(0, "layout.controls must be an array"); return undefined; }
    if (array_length(_l.controls) > 64) { __phonecontroller_fail(0, "a layout can have 64 controls"); return undefined; }
    var _page = _l[$ "page"];
    if (_page != undefined && !__phonecontroller_good_file_name(_page)) { __phonecontroller_fail(0, "layout.page must be a name from phonecontroller_serve_file"); return undefined; }
    for (var _i = 0; _i < array_length(_l.controls); _i++)
    {
        var _c = _l.controls[_i], _where = "control " + string(_i);
        if (!is_struct(_c)) { __phonecontroller_fail(0, _where + " is not a struct"); return undefined; }
        _c[$ "id"] ??= "control" + string(_i);
        var _bad = __phonecontroller_check_control(_c);
        if (_bad == "" && struct_exists(_ids, _c.id)) _bad = "the id is used twice";
        if (_bad != "") { __phonecontroller_fail(0, _where + " (" + string(_c.id) + "): " + _bad); return undefined; }
        struct_set(_ids, _c.id, true);
    }
    return json_stringify(_l);
}

/// @ignore
function __phonecontroller_check_control(_c)
{
    static _types = ["button", "stick", "dpad", "touchpad", "label", "text", "draw", "hand", "image"];
    if (!array_contains(_types, _c[$ "type"])) return "unknown type " + string(_c[$ "type"]);
    if (!is_string(_c.id) || _c.id == "" || string_length(_c.id) > 32) return "the id must be 1 to 32 characters";
    for (var _i = 1; _i <= string_length(_c.id); _i++)
    {
        var _ch = string_char_at(_c.id, _i);
        if (_ch != "_" && _ch != "-" && string_lettersdigits(_ch) != _ch) return "the id can have letters, digits, _ and -";
    }
    var _box = ["x", "y", "w", "h"];
    for (var _i = 0; _i < 4; _i++) if (!is_numeric(_c[$ _box[_i]])) return _box[_i] + " must be a number (percent of the screen)";
    if (_c.w <= 0 || _c.h <= 0) return "w and h must be over 0";
    var _img = _c[$ "image"];
    if (_img != undefined && _img != "" && !__phonecontroller_good_file_name(_img)) return "image must be a name from phonecontroller_serve_file";
    if (_c.type == "draw" && (!is_numeric(_c[$ "aspect"] ?? 1) || (_c[$ "aspect"] ?? 1) <= 0)) return "aspect must be over 0";
    if (_c.type == "hand")
    {
        if (!is_array(_c[$ "cards"] ?? [])) return "cards must be an array";
        var _cards = _c[$ "cards"] ?? [], _ids = {};
        for (var _i = 0; _i < array_length(_cards); _i++)
        {
            if (!is_struct(_cards[_i]) || !is_string(_cards[_i][$ "id"])) return "card " + string(_i) + " needs an id";
            if (struct_exists(_ids, _cards[_i].id)) return "two cards have the id " + _cards[_i].id;
            struct_set(_ids, _cards[_i].id, true);
        }
    }
    return "";
}

/// @ignore
function __phonecontroller_give_layout(_p, _text, _restart = false)
{
    if (_p.layout_text == _text && !_restart) return;
    _p.layout_text = _text;
    _p.layout = json_parse(_text);
    _p.revision++;
    var _old = _p.controls;
    _p.controls = {};
    _p.list = [];
    for (var _i = 0; _i < array_length(_p.layout.controls); _i++)
    {
        var _d = _p.layout.controls[_i], _c = new __PhoneControllerControl(_d.type, _d);
        struct_set(_p.controls, _d.id, _c);
        array_push(_p.list, _c);
        if (_d.type != "dpad") continue;
        var _ways = ["_up", "_down", "_left", "_right"];
        for (var _j = 0; _j < 4; _j++)
        {
            var _b = new __PhoneControllerControl("button", undefined);
            struct_set(_p.controls, _d.id + _ways[_j], _b);
            array_push(_p.list, _b);
        }
    }
    var _tilt = _p.layout[$ "tilt"] ?? false;
    if (is_string(_tilt) || _tilt)
    {
        var _t = new __PhoneControllerControl("tilt", undefined);
        struct_set(_p.controls, is_string(_tilt) ? _tilt : "tilt", _t);
        array_push(_p.list, _t);
    }
    // a button held while the layout changes was let go: say so if the new layout has it too
    var _names = struct_get_names(_p.controls);
    for (var _i = 0; _i < array_length(_names); _i++)
    {
        var _was = __phonecontroller_find(_old, _names[_i]);
        if (_was != undefined && _was.down) struct_get(_p.controls, _names[_i]).down = true;   // raw is false: released on the next frame
    }
    __phonecontroller_send(_p, { t: "layout", r: _p.revision, l: _p.layout });
}

// ---------------------------------------------------------------------------------------------------------------------
// Messages out
// ---------------------------------------------------------------------------------------------------------------------

/// @ignore
function __phonecontroller_send(_p, _message)
{
    if (!_p.connected) return false;
    return uws_send_text(_p.connection, json_stringify(_message)) == 0;
}

/// @ignore
function __phonecontroller_send_to(_player, _message)
{
    var _s = __phonecontroller();
    if (!_s.running) return __phonecontroller_not_running();
    if (_player == PHONECONTROLLER_ALL)
    {
        var _text = json_stringify(_message);
        for (var _i = 0; _i < array_length(_s.players); _i++) if (_s.players[_i] != undefined && _s.players[_i].connected) uws_send_text(_s.players[_i].connection, _text);
        return __phonecontroller_ok();
    }
    var _p = __phonecontroller_player(_player);
    if (_p == undefined) return __phonecontroller_no_player(_player);
    return __phonecontroller_send(_p, _message) ? __phonecontroller_ok() : __phonecontroller_fail(PhoneControllerError.NotConnected, "player " + string(_player) + "'s phone is not connected");
}

/// @ignore
function __phonecontroller_tell_you(_p) { __phonecontroller_send(_p, { t: "you", p: _p.index, name: _p.name, color: __phonecontroller_hex(_p.color) }); }

// ---------------------------------------------------------------------------------------------------------------------
// Who may talk to us
// ---------------------------------------------------------------------------------------------------------------------

/// Addresses of local networks and of this machine (RFC 1918, link-local, loopback; IPv6 unique local and link-local)
/// @ignore
function __phonecontroller_is_local(_ip)
{
    if (string_pos(":", _ip) > 0)
    {
        _ip = string_lower(_ip);
        if (_ip == "::1") return true;
        var _a = string_copy(_ip, 1, 2), _b = string_copy(_ip, 1, 3);
        return _a == "fc" || _a == "fd" || _b == "fe8" || _b == "fe9" || _b == "fea" || _b == "feb";
    }
    var _p = string_split(_ip, ".");
    if (array_length(_p) != 4) return false;
    for (var _i = 0; _i < 4; _i++)
    {
        var _v = __phonecontroller_int(_p[_i]);
        if (_v == undefined || _v < 0 || _v > 255 || string(_v) != _p[_i]) return false;
        _p[_i] = _v;
    }
    var _n0 = _p[0], _n1 = _p[1];
    return _n0 == 10 || _n0 == 127 || (_n0 == 192 && _n1 == 168) || (_n0 == 172 && _n1 >= 16 && _n1 <= 31) || (_n0 == 169 && _n1 == 254);
}

/// The page may be opened by address, as localhost, with a local name, or with a name in allowed_hosts. Anything else is
/// another web site whose name was pointed at this machine (DNS rebinding)
/// @ignore
function __phonecontroller_good_host(_host)
{
    _host = string_lower(_host);
    if (string_char_at(_host, 1) == "[") return true;
    var _colon = string_pos(":", _host);
    if (_colon > 0) _host = string_copy(_host, 1, _colon - 1);
    if (_host == "") return false;
    if (_host == "localhost" || string_ends_with(_host, ".local") || string_pos(".", _host) == 0) return true;
    var _p = string_split(_host, "."), _numbers = array_length(_p) == 4;
    for (var _i = 0; _i < array_length(_p) && _numbers; _i++) _numbers = __phonecontroller_int(_p[_i]) != undefined;
    if (_numbers) return true;
    var _allowed = __phonecontroller().config.allowed_hosts;
    for (var _i = 0; _i < array_length(_allowed); _i++) if (string_lower(_allowed[_i]) == _host) return true;
    return false;
}

/// @ignore
function __phonecontroller_header(_headers, _name)
{
    var _at = string_pos("\n" + _name + ": ", "\n" + _headers);
    if (_at == 0) return "";
    _at += string_length(_name) + 2;
    var _end = string_pos_ext("\n", _headers, _at);
    return string_copy(_headers, _at, ((_end == 0) ? string_length(_headers) + 1 : _end) - _at);
}

/// What we remember about one address: how much it asked for, and how often it guessed the code wrong
/// @ignore
function __phonecontroller_guest(_s, _address)
{
    var _g = _s.guests[? _address];
    if (_g == undefined)
    {
        if (ds_map_size(_s.guests) > 1000) ds_map_clear(_s.guests);
        _g = { asks: 300, at: _s.clock, wrong: 0, locked_until: -1, until_time: 0 };
        _s.guests[? _address] = _g;
    }
    _g.until_time = _s.clock + 120;
    return _g;
}

// ---------------------------------------------------------------------------------------------------------------------
// HTTP: the page
// ---------------------------------------------------------------------------------------------------------------------

/// @ignore
function __phonecontroller_on_request(_r)
{
    var _s = __phonecontroller();
    static _common = "X-Content-Type-Options: nosniff\nReferrer-Policy: no-referrer\nCache-Control: no-cache\nX-Frame-Options: SAMEORIGIN\n";
    static _plain = _common + "Content-Type: text/plain; charset=utf-8";
    if (!_s.running) { uws_http_respond(_r.request, 503, _plain, "The game is closing"); return; }
    var _c = _s.config, _host = __phonecontroller_header(_r.headers, "host");
    if (_c.local_only && !__phonecontroller_is_local(_r.address)) { uws_http_respond(_r.request, 403, _plain, "Only for phones on the same network"); return; }
    if (!__phonecontroller_good_host(_host)) { uws_http_respond(_r.request, 403, _plain, "Open the address shown by the game"); return; }
    if (_r.method != "GET" && _r.method != "HEAD") { uws_http_respond(_r.request, 405, _plain, "GET only"); return; }
    var _g = __phonecontroller_guest(_s, _r.address);
    _g.asks = min(300, _g.asks + (_s.clock - _g.at) * 60);
    _g.at = _s.clock;
    if (_g.asks < 1) { uws_http_respond(_r.request, 429, _plain, "Too many requests"); return; }
    _g.asks -= 1;

    var _path = string_delete(_r.url, 1, 1), _file = undefined;
    if (_path == "info")
    {
        var _info = { game: _c.game_name, ask: _c.ask_name, name_length: _c.name_length, rename: _c.allow_rename, code: _s.code != "", session: _s.session, version: PHONECONTROLLER_VERSION,
                      background: __phonecontroller_hex(_c.background), accent: __phonecontroller_hex(_c.accent), strings: _c.strings };
        uws_http_respond(_r.request, 200, _common + "Content-Type: application/json", json_stringify(_info));
        return;
    }
    // only names in these two lists exist: a path never reaches the disk
    if (string_starts_with(_path, "files/")) _file = __phonecontroller_find(_s.files, string_delete(_path, 1, 6));
    else if (_path == "" || (string_length(_path) <= 8 && string_lettersdigits(_path) == _path)) _file = struct_get(_s.core_files, "index.html");   // "/" or "/CODE"
    else if (_path != "index.html") _file = __phonecontroller_find(_s.core_files, _path);
    if (_file == undefined) { uws_http_respond(_r.request, 404, _plain, "Not found"); return; }

    // the page may only load things from here and only talk to here
    var _headers = _common + "Content-Type: " + _file.mime + "\nContent-Security-Policy: default-src 'self' data: blob:; style-src 'self' 'unsafe-inline'; connect-src 'self' ws://" + _host + " wss://" + _host
                 + "; frame-ancestors 'self'; base-uri 'none'; form-action 'self'";
    if (string_starts_with(_path, "files/")) _headers += "; script-src 'self' 'unsafe-inline'";   // the game's own pages may have scripts inside
    if (struct_exists(_file, "buffer")) uws_http_respond_buffer(_r.request, 200, _headers, _file.buffer, 0, buffer_get_size(_file.buffer));
    else uws_http_respond(_r.request, 200, _headers, _file.text);
}

// ---------------------------------------------------------------------------------------------------------------------
// WebSocket: the phones
// ---------------------------------------------------------------------------------------------------------------------

/// @ignore
function __phonecontroller_on_open(_e)
{
    var _s = __phonecontroller();
    if (!_s.running || _e.server != _s.server) return;
    var _host = __phonecontroller_header(_e.headers, "host"), _origin = __phonecontroller_header(_e.headers, "origin");
    // a browser always says which page opened the connection: only ours may
    var _mine = _origin == "" || _origin == "http://" + _host || _origin == "https://" + _host;
    if (!_mine || !__phonecontroller_good_host(_host) || (_s.config.local_only && !__phonecontroller_is_local(_e.address))) { uws_close(_e.connection, 4003, "not allowed"); return; }
    if (ds_map_size(_s.conns) >= _s.config.max_players + 32) { uws_close(_e.connection, 4002, "too many connections"); return; }
    _s.conns[? _e.connection] = { player: undefined, address: _e.address, heard: _s.clock, real_at: get_timer(), messages: 600, bytes: 262144, ping: 0, ping_at: 0 };
}

/// @ignore
function __phonecontroller_on_close(_e)
{
    var _s = __phonecontroller();
    if (!_s.running || _e.server != _s.server) return;
    __phonecontroller_drop_conn(_s, _e.connection, -1, "");
}

/// Forgets a connection. _code: -1 = it is closed already, 0 = cut it, 4000... = close it with that reason
/// @ignore
function __phonecontroller_drop_conn(_s, _id, _code, _why)
{
    var _c = _s.conns[? _id];
    if (_c == undefined) return;
    ds_map_delete(_s.conns, _id);
    if (_code == 0) uws_terminate(_id);
    if (_code > 0) uws_close(_id, _code, _why);
    var _p = _c.player;
    if (_p == undefined || _p.connection != _id) return;
    _p.connected = false;
    _p.connection = -1;
    _p.lost_at = _s.clock;
    for (var _i = 0; _i < array_length(_p.list); _i++) _p.list[_i].let_go();
    if (_code != 4007) _s.config.on_disconnect(_p.index);
}

/// @ignore
function __phonecontroller_remove(_s, _p)
{
    if (_s.players[_p.index] != _p) return;
    _s.players[_p.index] = undefined;
    _s.config.on_leave(_p.index);
}

/// @ignore
function __phonecontroller_on_message(_e)
{
    var _s = __phonecontroller();
    if (_e.binary) uws_message_free(_e.message);
    if (!_s.running || _e.server != _s.server) return;
    var _c = _s.conns[? _e.connection];
    if (_c == undefined) return;

    // how much a phone may send: 120 messages and 64 KB a second, counted in real time, so that what piled up while the game
    // was frozen is not held against it
    var _now = get_timer(), _t = (_now - _c.real_at) / 1000000;
    _c.real_at = _now;
    _c.messages = min(max(600, _t * 120), _c.messages + _t * 120) - 1;
    _c.bytes = min(max(262144, _t * 65536), _c.bytes + _t * 65536) - _e.size;
    if (_c.messages < 0 || _c.bytes < 0) { __phonecontroller_drop_conn(_s, _e.connection, 4008, "too many messages"); return; }
    if (_e.binary) return;
    var _text = _e.text, _p = _c.player;

    if (_p != undefined)
    {
        _c.heard = _s.clock;
        switch (string_char_at(_text, 1))
        {
            case "i": __phonecontroller_input(_p, _text); return;
            case "p":
                if (_c.ping_at > 0 && _text == "p" + string(_c.ping))
                {
                    var _ms = (_now - _c.ping_at) / 1000;
                    _p.latency = (_p.latency == 0) ? _ms : lerp(_p.latency, _ms, 0.3);
                    _c.ping_at = 0;
                }
                return;
        }
    }
    // everything else is JSON. Refuse absurd nesting before parsing it
    if (string_char_at(_text, 1) != "{" || string_count("[", _text) + string_count("{", _text) > 400) return;
    var _m = undefined;
    try { _m = json_parse(_text); } catch (_ex) { return; }
    if (!is_struct(_m)) return;
    if (_p == undefined)
    {
        if (_m[$ "t"] == "hello") __phonecontroller_hello(_s, _e.connection, _c, _m);
        return;
    }
    switch (_m[$ "t"])
    {
        case "text": __phonecontroller_got_text(_s, _p, _m); break;
        case "draw": __phonecontroller_got_drawing(_s, _p, _m); break;
        case "card": __phonecontroller_got_cards(_s, _p, _m); break;
        case "msg": if (is_string(_m[$ "n"])) _s.config.on_message(_p.index, _m.n, _m[$ "d"]); break;
        case "name":
            var _name = is_string(_m[$ "s"]) ? string_trim(__phonecontroller_clean_text(_m.s, _s.config.name_length)) : "";
            if (!_s.config.allow_rename || _name == "" || _name == _p.name) break;
            _p.name = _name;
            __phonecontroller_tell_you(_p);
            _s.config.on_rename(_p.index, _name);
            break;
        case "bye":
            __phonecontroller_drop_conn(_s, _e.connection, 4007, "bye");
            __phonecontroller_remove(_s, _p);
            break;
    }
}

/// The first message of a phone: who it is and the code
/// @ignore
function __phonecontroller_hello(_s, _id, _c, _m)
{
    var _cfg = _s.config, _token = _m[$ "id"], _features = is_struct(_m[$ "f"]) ? _m.f : {};
    if (_m[$ "v"] != __PHONECONTROLLER_PROTOCOL) { __phonecontroller_drop_conn(_s, _id, 4006, "version"); return; }
    if (!is_string(_token) || string_length(_token) != 32 || string_lettersdigits(_token) != _token) { __phonecontroller_drop_conn(_s, _id, 4003, "not allowed"); return; }
    if (struct_exists(_s.banned, _token)) { __phonecontroller_drop_conn(_s, _id, 4007, "kicked"); return; }

    var _p = undefined, _free = -1;
    for (var _i = array_length(_s.players) - 1; _i >= 0; _i--)
    {
        if (_s.players[_i] == undefined) _free = _i;
        else if (_s.players[_i].token == _token) _p = _s.players[_i];
    }
    var _back = _p != undefined;
    if (_back)
    {
        // the same phone again: after a lock, a lost Wi-Fi or a reload, or in a second tab. The newest connection stays
        if (_p.connection != -1)
        {
            var _old = _s.conns[? _p.connection];
            if (_old != undefined) _old.player = undefined;
            __phonecontroller_drop_conn(_s, _p.connection, 4009, "replaced");
            for (var _i = 0; _i < array_length(_p.list); _i++) _p.list[_i].let_go();
        }
    }
    else
    {
        var _g = __phonecontroller_guest(_s, _c.address);
        if (_s.clock < _g.locked_until) { __phonecontroller_drop_conn(_s, _id, 4005, "wait"); return; }
        if (_s.code != "" && _m[$ "code"] != _s.code)
        {
            _g.wrong++;
            if (_g.wrong >= 10) { _g.locked_until = _s.clock + 60; _g.wrong = 5; }
            __phonecontroller_drop_conn(_s, _id, 4001, "code");
            return;
        }
        _g.wrong = 0;
        if (!_s.join_open) { __phonecontroller_drop_conn(_s, _id, 4004, "closed"); return; }
        if (_free < 0) { __phonecontroller_drop_conn(_s, _id, 4002, "full"); return; }
        var _name = is_string(_m[$ "name"]) ? string_trim(__phonecontroller_clean_text(_m.name, _cfg.name_length)) : "";
        if (_name == "") _name = "Player " + string(_free + 1);
        _p = new __PhoneControllerPlayer(_free, _token, _name, _cfg.colors[_free mod array_length(_cfg.colors)]);
        _s.players[_free] = _p;
    }
    _c.player = _p;
    _c.heard = _s.clock;
    _p.connection = _id;
    _p.connected = true;
    _p.address = _c.address;
    _p.can_vibrate = (_features[$ "vibrate"] ?? false) == true;
    _p.can_tilt = (_features[$ "tilt"] ?? false) == true;
    __phonecontroller_send(_p, { t: "welcome", p: _p.index, name: _p.name, color: __phonecontroller_hex(_p.color), s: _s.session });
    if (_back)
    {
        _p.revision++;   // its controls start from nothing: input sent before this is old
        __phonecontroller_send(_p, { t: "layout", r: _p.revision, l: _p.layout });
        __phonecontroller_send_strokes(_p);
        _cfg.on_reconnect(_p.index);
    }
    else
    {
        var _first = _p.revision;
        _cfg.on_join(_p.index);
        // the default layout, unless on_join gave another one
        if (_s.running && _p.revision == _first && _s.players[_p.index] == _p) __phonecontroller_give_layout(_p, __phonecontroller_prepare_layout(_cfg.layout));
    }
}

/// A phone that comes back gets what it had drawn
/// @ignore
function __phonecontroller_send_strokes(_p)
{
    for (var _i = 0; _i < array_length(_p.list); _i++)
    {
        var _c = _p.list[_i], _out = [];
        if (_c.type != "draw") continue;
        for (var _j = 0; _j < array_length(_c.drawing.strokes); _j++)
        {
            var _k = _c.drawing.strokes[_j], _n = array_length(_k.points), _pts = array_create(_n);
            for (var _q = 0; _q < _n; _q++) _pts[_q] = round(_k.points[_q] * 2000);
            array_push(_out, { k: _k.key, c: __phonecontroller_hex(_k.color), w: _k.width, p: _pts });
        }
        if (array_length(_out) > 0) __phonecontroller_send(_p, { t: "strokes", id: _c.def.id, s: _out });
    }
}

/// "i<layout>;a=1;move=530,-200;dpad=5": the changes since the last message, in order
/// @ignore
function __phonecontroller_input(_p, _text)
{
    var _parts = string_split(_text, ";", false, 80);
    if (_parts[0] != "i" + string(_p.revision)) return;   // for a layout that is gone
    for (var _i = 1; _i < array_length(_parts); _i++)
    {
        var _at = string_pos("=", _parts[_i]);
        if (_at < 2) continue;
        var _id = string_copy(_parts[_i], 1, _at - 1), _c = __phonecontroller_find(_p.controls, _id);
        if (_c == undefined || !_c.usable()) continue;
        var _v = string_split(string_delete(_parts[_i], 1, _at), ",", false, 4), _n = array_length(_v);
        for (var _j = 0; _j < _n; _j++) _v[_j] = __phonecontroller_int(_v[_j]);
        if (array_contains(_v, undefined)) continue;
        switch (_c.type)
        {
            case "button":
                if (_c.def != undefined) _c.set(_v[0] != 0);   // "dpad_up" is the game's name: the phone sends "dpad"
                break;
            case "stick": case "tilt":
                if (_n < 2) break;
                _c.x = clamp(_v[0] / 1000, -1, 1);
                _c.y = clamp(_v[1] / 1000, -1, 1);
                break;
            case "touchpad":
                if (_n < 3) break;
                _c.x = clamp(_v[0] / 1000, 0, 1);
                _c.y = clamp(_v[1] / 1000, 0, 1);
                _c.set(_v[2] != 0);
                break;
            case "dpad":
                var _mask = _v[0] & 15, _up = (_mask & 1) != 0, _down = (_mask & 2) != 0, _left = (_mask & 4) != 0, _right = (_mask & 8) != 0;
                struct_get(_p.controls, _id + "_up").set(_up);
                struct_get(_p.controls, _id + "_down").set(_down);
                struct_get(_p.controls, _id + "_left").set(_left);
                struct_get(_p.controls, _id + "_right").set(_right);
                _c.set(_mask != 0);
                _c.x = _right - _left;
                _c.y = _down - _up;
                break;
        }
    }
}

/// The control a message is about, if it is of the right type and can be used
/// @ignore
function __phonecontroller_target(_p, _m, _type)
{
    if (_m[$ "r"] != _p.revision || !is_string(_m[$ "id"])) return undefined;
    var _c = __phonecontroller_find(_p.controls, _m.id);
    return (_c != undefined && _c.type == _type && _c.usable()) ? _c : undefined;
}

/// @ignore
function __phonecontroller_got_text(_s, _p, _m)
{
    var _c = __phonecontroller_target(_p, _m, "text");
    if (_c == undefined || !is_string(_m[$ "s"])) return;
    _c.text = __phonecontroller_clean_text(_m.s, _c.def[$ "max"] ?? 40, _c.def[$ "lines"] ?? false);
    _c.def.value = (_c.def[$ "keep"] ?? true) ? _c.text : "";   // what the phone shows again after a reconnection
    _s.config.on_text(_p.index, _m.id, _c.text);
}

/// @ignore
function __phonecontroller_got_cards(_s, _p, _m)
{
    var _c = __phonecontroller_target(_p, _m, "hand");
    if (_c == undefined || !is_array(_m[$ "c"])) return;
    var _max = _c.def[$ "pick"] ?? 1, _cards = _c.def[$ "cards"] ?? [], _n = array_length(_m.c), _out = [];
    if (_n < 1 || _n > _max) return;
    for (var _i = 0; _i < _n; _i++)
    {
        // only cards this player really has, each one once
        var _has = false;
        for (var _j = 0; _j < array_length(_cards) && !_has; _j++) _has = _cards[_j].id == _m.c[_i] && (_cards[_j][$ "enabled"] ?? true);
        if (!_has || array_contains(_out, _m.c[_i])) return;
        array_push(_out, _m.c[_i]);
    }
    _s.config.on_cards(_p.index, _m.id, _out);
}

/// @ignore
function __phonecontroller_got_drawing(_s, _p, _m)
{
    var _c = __phonecontroller_target(_p, _m, "draw");
    if (_c == undefined) return;
    var _d = _c.drawing;
    switch (_m[$ "o"])
    {
        case "line":
            if (!is_numeric(_m[$ "k"])) return;
            var _pts = _m[$ "p"], _n = is_array(_pts) ? array_length(_pts) : 0, _last = array_length(_d.strokes) - 1;
            if (_n < 2 || _n > 1000 || (_n & 1) != 0 || _d.points + _n > 40000) return;   // 20000 points a drawing
            for (var _i = 0; _i < _n; _i++) if (!is_numeric(_pts[_i]) || is_nan(_pts[_i])) return;
            if (_last < 0 || _d.strokes[_last].key != _m[$ "k"])
            {
                var _w = (is_numeric(_m[$ "w"]) && !is_nan(_m.w)) ? clamp(_m.w, 0.001, 0.2) : 0.015;
                array_push(_d.strokes, { key: _m[$ "k"], color: __phonecontroller_color(_m[$ "c"]), width: _w, points: [] });
                _last++;
            }
            for (var _i = 0; _i < _n; _i++) array_push(_d.strokes[_last].points, clamp(_pts[_i] / 2000, 0, 1));
            _d.points += _n;
            _d.done = false;
            break;
        case "undo":
            if (array_length(_d.strokes) > 0) _d.points -= array_length(array_pop(_d.strokes).points);
            _d.done = false;
            break;
        case "clear":
            _d.strokes = [];
            _d.points = 0;
            _d.done = false;
            break;
        case "done":
            _d.done = true;
            _s.config.on_drawing(_p.index, _m.id, _d);
            break;
    }
}
