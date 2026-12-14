/// GMPhoneController_sim: a pretend phone inside the game. It joins through the real network code (a WebSocket to this same
/// machine) and speaks the page's messages, so a game can be tried, and tested automatically, without a phone.
/// Optional: leave this script out of a game that does not use it. Needs GMPhoneController_server.

/// @desc Opens a pretend phone and joins. What it gets from the game is in its fields; its methods do what fingers do.
/// @param {Struct} [_options] `name`, `code` (default: the game's), `id` (32 hex digits; the same id comes back as the same
/// player), `port` (default: the game's), `headers` (extra request headers), `features` ({ vibrate, tilt })
/// @returns {Struct.PhoneControllerSim}
function phonecontroller_sim_create(_options = {}) { return new PhoneControllerSim(_options); }

/// @desc A pretend phone. Fields: `state` ("connecting", "joined" or "closed"), `close_code`, `player`, `name`, `color`,
/// `layout`, `layouts` (how many it got), `changes` (from phonecontroller_set_control), `vibrations`, `toasts`, `messages`
/// ([name, data]), `frozen` (true: a locked phone, it stops answering).
/// @param {Struct} _options see phonecontroller_sim_create
function PhoneControllerSim(_options) constructor
{
    options = _options;
    token = _options[$ "id"] ?? phonecontroller_random_hex(16);
    state = "closed";
    close_code = 0;
    player = -1;
    name = "";
    color = "";
    layout = undefined;
    layouts = 0;
    revision = 0;
    changes = [];
    vibrations = [];
    toasts = [];
    messages = [];
    frozen = false;
    strokes = [];          // what the game sent back of a drawing, after a reconnection
    stroke = 0;
    connection = -1;

    /// @desc Connects (again). Called by the constructor.
    static connect = function()
    {
        state = "connecting";
        close_code = 0;
        var _port = options[$ "port"] ?? phonecontroller_get_port();
        var _o = new UwsClientSettings();
        _o.headers = options[$ "headers"] ?? "";
        connection = uws_client_connect("ws://127.0.0.1:" + string(_port) + "/ws", _o,
            function(_e)
            {
                if (_e.connection != connection) return;
                if (options[$ "silent"] ?? false) return;
                raw(json_stringify({ t: "hello", v: options[$ "version"] ?? 1, id: token, code: options[$ "code"] ?? phonecontroller_get_code(),
                                     name: options[$ "name"] ?? "Sim", f: options[$ "features"] ?? { vibrate: true, tilt: false } }));
            },
            function(_e) { if (_e.connection == connection && !frozen) __receive(_e.text); },
            function(_e) { if (_e.connection == connection) { state = "closed"; close_code = _e.code; } });
    };

    /// @ignore
    static __receive = function(_text)
    {
        if (string_char_at(_text, 1) == "k") { raw("p" + string_delete(_text, 1, 1)); return; }
        var _m = json_parse(_text);
        switch (_m.t)
        {
            case "welcome": state = "joined"; player = _m.p; name = _m.name; color = _m.color; break;
            case "you": name = _m.name; color = _m.color; break;
            case "layout": layout = _m.l; revision = _m.r; layouts++; break;
            case "set": array_push(changes, _m); break;
            case "vib": array_push(vibrations, _m.p); break;
            case "strokes": strokes = _m.s; break;
            case "toast": array_push(toasts, _m.s); break;
            case "msg": array_push(messages, [_m.n, _m[$ "d"]]); break;
        }
    };

    /// @desc Sends any text as it is.
    static raw = function(_text) { return uws_send_text(connection, _text); };
    /// @ignore
    static __input = function(_text) { return raw("i" + string(revision) + ";" + _text); };

    /// @desc Holds a button down until release.
    static press = function(_button) { return __input(_button + "=1"); };
    /// @desc Lets go of a button.
    static release = function(_button) { return __input(_button + "=0"); };
    /// @desc Down and up in one message, quicker than a frame.
    static tap = function(_button) { return __input(_button + "=1;" + _button + "=0"); };
    /// @desc Moves a stick and leaves it there.
    /// @param {String} _stick
    /// @param {Real} _x -1 to 1
    /// @param {Real} _y -1 to 1
    static stick = function(_stick, _x, _y) { return __input(_stick + "=" + string(round(_x * 1000)) + "," + string(round(_y * 1000))); };
    /// @desc 1 up, 2 down, 4 left, 8 right, added.
    static dpad = function(_dpad, _mask) { return __input(_dpad + "=" + string(_mask)); };
    /// @desc A finger on a touchpad, 0 to 1.
    static touch = function(_pad, _x, _y, _down = true) { return __input(_pad + "=" + string(round(_x * 1000)) + "," + string(round(_y * 1000)) + "," + (_down ? "1" : "0")); };
    /// @desc Types a text and taps Send.
    static write = function(_control, _text) { return raw(json_stringify({ t: "text", r: revision, id: _control, s: _text })); };
    /// @desc Plays cards of a hand: an array of their ids.
    static play = function(_control, _cards) { return raw(json_stringify({ t: "card", r: revision, id: _control, c: _cards, a: "play" })); };
    /// @desc One stroke: points from 0 to 1, [x, y, x, y...].
    static draw_stroke = function(_control, _points, _color = "#d63b3b", _width = 0.02)
    {
        var _p = array_create(array_length(_points));
        for (var _i = 0; _i < array_length(_points); _i++) _p[_i] = round(_points[_i] * 2000);
        stroke++;
        return raw(json_stringify({ t: "draw", r: revision, id: _control, o: "line", k: stroke, c: _color, w: _width, p: _p }));
    };
    /// @desc "undo", "clear" or "done".
    static draw_action = function(_control, _what) { return raw(json_stringify({ t: "draw", r: revision, id: _control, o: _what })); };
    /// @desc A message of a page of your own: the game's on_message gets it.
    static send = function(_name, _data = undefined) { return raw(json_stringify({ t: "msg", n: _name, d: _data })); };
    /// @desc Changes the player's name.
    static rename = function(_name) { return raw(json_stringify({ t: "name", s: _name })); };
    /// @desc Leaves the game for good.
    static leave = function() { return raw("{\"t\":\"bye\"}"); };
    /// @desc Loses the network without a word.
    static drop = function() { uws_terminate(connection); };

    connect();
}
