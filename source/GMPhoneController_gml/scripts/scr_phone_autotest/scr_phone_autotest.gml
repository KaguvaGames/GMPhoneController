// Unattended autotest: set GMPHONE_AUTOTEST=1 in the environment, or start the game with -phone_autotest.
// Pretend phones (GMPhoneController_sim) join through the real server on this same machine and try everything, also what a
// broken or hostile page would do. Then a whole party with 8 bots, and the controller test room, with screenshots.
// Output in the save folder: gmphone_autotest_log.txt ("done pass=N fail=M" last) and gmphone_autotest_*.png
// GMPHONE_SERVE=1 instead opens the controller test and changes its layout when a phone sends "page" (tools/web/test_page.mjs).

function phone_autotest_wanted()
{
    static _wanted = undefined;
    if (_wanted != undefined) return _wanted;
    _wanted = environment_get_variable("GMPHONE_AUTOTEST") == "1";
    for (var _i = 0; _i < parameter_count(); _i++) if (parameter_string(_i) == "-phone_autotest") _wanted = true;
    return _wanted;
}

function PhoneAutotest() constructor
{
    pass = 0;
    fail = 0;
    error_text = "";     // of an exception in this step
    suite = "";
    steps = [];
    index = -1;
    began = 0;
    began_steps = 0;       // steps since then: on a slow machine a wait also lasts a number of frames
    frames = 0;
    on_draw = undefined;
    finished = false;
    events = [];         // "join 0", "text 0 text hello"...
    last_cards = [];
    last_data = undefined;
    last_drawing = undefined;
    watch = undefined;
    a = undefined;       // pretend phones
    b = undefined;
    c = undefined;
    d = undefined;
    e = undefined;
    many = [];
    worst = 0;
    frame_at = get_timer();
    socket = -1;
    request = "";
    reply = "";
    blocker = -1;
    shots = {};

    static log = function(_line)
    {
        show_debug_message("[GMPhoneController autotest] " + _line);
        var _f = file_text_open_append("gmphone_autotest_log.txt");
        file_text_write_string(_f, _line);
        file_text_writeln(_f);
        file_text_close(_f);
    };
    static check = function(_name, _ok, _detail = "")
    {
        if (error_text != "" && !_ok) _detail = string(_detail) + " exception: " + error_text;
        error_text = "";
        if (_ok) pass++; else fail++;
        log((_ok ? "PASS " : "FAIL ") + suite + ": " + _name + ((_detail == "") ? "" : "  (" + string(_detail) + ")") + (_ok ? "" : "  last_error='" + phonecontroller_last_error() + "'"));
    };
    static equal = function(_name, _got, _want)
    {
        var _ok = string(_got) == string(_want);
        check(_name, _ok, _ok ? "" : "got " + string(_got) + ", expected " + string(_want));
    };
    /// Runs once
    static now = function(_name, _run) { array_push(steps, { suite: suite, name: _name, run: _run, till: undefined, ms: 0, quiet: false }); };
    /// Runs once, then waits until _till() is true
    static wait = function(_name, _run, _till, _ms = 4000) { array_push(steps, { suite: suite, name: _name, run: _run, till: _till, ms: _ms, quiet: false }); };
    /// Runs once, waits _ms, and then _check() must be true: for things that must not happen
    static still = function(_name, _run, _check, _ms = 250) { array_push(steps, { suite: suite, name: _name, run: _run, till: _check, ms: _ms, quiet: true }); };

    static happened = function(_event) { return array_contains(events, _event); };
    static times = function(_event) { var _n = 0; for (var _i = 0; _i < array_length(events); _i++) if (events[_i] == _event) _n++; return _n; };
    static note = function(_event) { array_push(events, _event); };
    static watching = function(_player, _control) { watch = { player: _player, control: _control, pressed: 0, released: 0, held: 0 }; };
    static pl = function(_i) { return phonecontroller_get_player(_i); };

    handlers = {};
    on_join = function(_i) { note("join " + string(_i)); };
    on_leave = function(_i) { note("leave " + string(_i)); };
    on_disconnect = function(_i) { note("disconnect " + string(_i)); };
    on_reconnect = function(_i) { note("reconnect " + string(_i)); };
    on_rename = function(_i, _name) { note("rename " + string(_i) + " " + _name); };
    on_message = function(_i, _name, _data) { note("message " + string(_i) + " " + _name); last_data = _data; };
    on_text = function(_i, _control, _text) { note("text " + string(_i) + " " + _control + " " + _text); };
    on_cards = function(_i, _control, _cards) { note("cards " + string(_i) + " " + _control); last_cards = _cards; };
    on_drawing = function(_i, _control, _drawing) { note("drawing " + string(_i) + " " + _control); last_drawing = _drawing; };
    on_url = function(_url) { note("url"); };
    static open = function(_more = {})
    {
        var _s = { on_join: on_join, on_leave: on_leave, on_disconnect: on_disconnect, on_reconnect: on_reconnect, on_rename: on_rename, on_message: on_message, on_text: on_text,
                   on_cards: on_cards, on_drawing: on_drawing, on_url: on_url, port: 8421 };
        var _n = struct_get_names(_more);
        for (var _i = 0; _i < array_length(_n); _i++) struct_set(_s, _n[_i], struct_get(_more, _n[_i]));
        events = [];
        return phonecontroller_start(_s);
    };

    /// One HTTP request, written byte by byte: no library tidies up the path or the headers
    static http = function(_path, _method = "GET", _host = undefined, _more = "")
    {
        if (socket >= 0) network_destroy(socket);
        reply = "";
        request = _method + " " + _path + " HTTP/1.1\r\nHost: " + (_host ?? "127.0.0.1:" + string(phonecontroller_get_port())) + "\r\n" + _more + "Connection: close\r\n\r\n";
        socket = network_create_socket(network_socket_tcp);
        if (network_connect_raw(socket, "127.0.0.1", phonecontroller_get_port()) < 0) { reply = "no connection"; return; }
        var _b = buffer_create(string_byte_length(request), buffer_fixed, 1);
        buffer_write(_b, buffer_text, request);
        network_send_raw(socket, _b, buffer_get_size(_b));
        buffer_delete(_b);
    };
    static network = function(_map)
    {
        if (_map[? "type"] != network_type_data || _map[? "id"] != socket) return;
        var _b = _map[? "buffer"], _n = _map[? "size"];
        for (var _i = 0; _i < _n; _i++) { var _v = buffer_peek(_b, _i, buffer_u8); reply += (_v > 0 && _v < 128) ? chr(_v) : "?"; }   // one character per byte
    };
    static status = function() { return string_copy(reply, 10, 3); };
    static head = function(_text) { return string_pos(string_lower(_text), string_lower(reply)) > 0 && string_pos(string_lower(_text), string_lower(reply)) < string_pos("\r\n\r\n", reply); };
    static body_size = function() { return string_length(reply) - string_pos("\r\n\r\n", reply) - 3; };
    static got = function(_status) { return string_pos("\r\n\r\n", reply) > 0 && status() == _status; };

    // =================================================================================================================
    suite = "errors";
    now("nothing works before the start", function()
    {
        check("not running", !phonecontroller_is_running() && phonecontroller_get_url() == "" && phonecontroller_get_code() == "" && phonecontroller_get_port() == 0);
        equal("set_layout before start", phonecontroller_set_layout(0, phonecontroller_layout_buzzer()), PhoneControllerError.NotRunning);
        equal("vibrate before start", phonecontroller_vibrate(PHONECONTROLLER_ALL, 10), PhoneControllerError.NotRunning);
        equal("stop before start", phonecontroller_stop(), PhoneControllerError.NotRunning);
        equal("serve_text before start", phonecontroller_serve_text("a.txt", "a"), PhoneControllerError.NotRunning);
        check("input before start", !phonecontroller_button_check(0, "a") && phonecontroller_axis_x(0, "move") == 0 && phonecontroller_get_players() != undefined);
        check("the error has a text", phonecontroller_last_error() != "");
    });
    now("bad settings", function()
    {
        equal("not a struct", phonecontroller_start(5), PhoneControllerError.InvalidArgument);
        equal("unknown setting", open({ max_player: 4 }), PhoneControllerError.InvalidArgument);
        equal("wrong type", open({ game_name: 5 }), PhoneControllerError.InvalidArgument);
        equal("callback that is not a function", open({ on_join: "hello" }), PhoneControllerError.InvalidArgument);
        equal("0 players", open({ max_players: 0 }), PhoneControllerError.InvalidArgument);
        equal("65 players", open({ max_players: 65 }), PhoneControllerError.InvalidArgument);
        equal("port 70000", open({ port: 70000 }), PhoneControllerError.InvalidArgument);
        equal("code in small letters", open({ code: "abc" }), PhoneControllerError.InvalidArgument);
        equal("code too long", open({ code: "ABCDEFGHI" }), PhoneControllerError.InvalidArgument);
        equal("bad default layout", open({ layout: { controls: [{ type: "lever", id: "a", x: 0, y: 0, w: 10, h: 10 }] } }), PhoneControllerError.InvalidLayout);
        check("still not running", !phonecontroller_is_running());
    });
    now("native part", function()
    {
        var _list = phonecontroller_get_adapters(), _text = "";
        check("get_adapters gives an array", is_array(_list));
        for (var _i = 0; _i < array_length(_list); _i++) _text += (_i > 0 ? ", " : "") + _list[_i].address + " kind " + string(_list[_i].kind) + (_list[_i].is_default ? " default" : "");
        log("INFO adapters: " + _text);
        check("every address is a local IPv4", array_all(_list, function(_x) { return array_length(string_split(_x.address, ".")) == 4; }));
        var _h1 = phonecontroller_random_hex(16), _h2 = phonecontroller_random_hex(16);
        check("random_hex", string_length(_h1) == 32 && string_length(_h2) == 32 && _h1 != _h2);
        equal("random_hex of nothing", phonecontroller_random_hex(0), "");
        check("a free port is free", phonecontroller_port_is_free(8499));
        blocker = network_create_server_raw(network_socket_tcp, 8421, 4);
        check("a taken port is taken", blocker >= 0 && !phonecontroller_port_is_free(8421));
        equal("only that port: ListenFailed", open({ port_tries: 1 }), PhoneControllerError.ListenFailed);
        equal("with more tries it starts", open(), PhoneControllerError.Ok);
        equal("on the next port", phonecontroller_get_port(), 8422);
        equal("start twice", open(), PhoneControllerError.AlreadyRunning);
        equal("stop", phonecontroller_stop(), PhoneControllerError.Ok);
        network_destroy(blocker);
    });

    // =================================================================================================================
    suite = "start";
    now("start", function()
    {
        equal("start", open({ max_players: 4, timeout: 2, reconnect_time: 60, game_name: "Test \"<b>\" game", colors: [c_red, c_lime, c_blue, c_yellow] }), PhoneControllerError.Ok);
        var _code = phonecontroller_get_code();
        check("a code of 4 letters", string_length(_code) == 4 && string_letters(_code) == _code && string_upper(_code) == _code, _code);
        var _url = phonecontroller_get_url();
        check("the URL has the address, the port and the code", _url == "" || (string_pos("http://", _url) == 1 && string_ends_with(_url, ":" + string(phonecontroller_get_port()) + "/" + _code)), _url);
        equal("set_address", phonecontroller_set_address("192.168.7.7"), PhoneControllerError.Ok);
        equal("the new URL", phonecontroller_get_url(), "http://192.168.7.7:" + string(phonecontroller_get_port()) + "/" + _code);
        check("on_url", happened("url"));
        equal("short address", phonecontroller_get_short_address(), "192.168.7.7:" + string(phonecontroller_get_port()));
        equal("new_code", phonecontroller_new_code("PLAY7"), PhoneControllerError.Ok);
        equal("the code", phonecontroller_get_code(), "PLAY7");
        equal("new_code with bad letters", phonecontroller_new_code("no!"), PhoneControllerError.InvalidArgument);
        phonecontroller_set_address("");
        equal("nobody yet", phonecontroller_player_count(), 0);
        equal("a player that does not exist", phonecontroller_set_layout(0, phonecontroller_layout_buzzer()), PhoneControllerError.InvalidPlayer);
        equal("player -5", phonecontroller_set_name(-5, "x"), PhoneControllerError.InvalidPlayer);
        equal("player \"a\"", phonecontroller_kick("a"), PhoneControllerError.InvalidPlayer);
        check("get_player of nobody", phonecontroller_get_player(0) == undefined && phonecontroller_get_name(0) == "" && phonecontroller_get_color(0) == c_white);
    });

    // =================================================================================================================
    suite = "input";
    wait("a phone joins", function() { a = phonecontroller_sim_create({ name: "Ana" }); }, function() { return a.layout != undefined; });
    now("who joined", function()
    {
        equal("state", a.state, "joined");
        equal("on_join, once", times("join 0"), 1);
        equal("name", phonecontroller_get_name(0), "Ana");
        equal("colour", phonecontroller_get_color(0), c_red);
        equal("colour on the phone", a.color, "#ff0000");
        check("slot", phonecontroller_is_connected(0) && phonecontroller_player_exists(0) && !phonecontroller_player_exists(1));
        equal("the default layout is a gamepad", a.layout.controls[0].type + a.layout.controls[1].id, "sticka");
        pl(0).data.gold = 7;
    });
    wait("press", function() { watching(0, "a"); a.press("a"); }, function() { return watch.held > 5; });
    still("pressed lasts one frame", function() {}, function() { return watch.pressed == 1 && watch.released == 0 && phonecontroller_button_check(0, "a") && !phonecontroller_button_check(0, "b"); });
    wait("release", function() { a.release("a"); }, function() { return watch.released == 1; });
    still("released lasts one frame", function() {}, function() { return watch.released == 1 && watch.pressed == 1 && !phonecontroller_button_check(0, "a"); });
    wait("a tap quicker than a frame is not lost", function() { watching(0, "a"); a.tap("a"); }, function() { return watch.pressed == 1 && watch.released == 1; });
    still("and counts once", function() {}, function() { return watch.pressed == 1 && watch.released == 1 && watch.held == 1; });
    wait("anybody", function() { watching(PHONECONTROLLER_ALL, "b"); a.tap("b"); }, function() { return watch.pressed == 1 && watch.released == 1; });
    wait("stick", function() { a.stick("move", -0.5, 0.25); }, function() { return phonecontroller_axis_x(0, "move") == -0.5 && phonecontroller_axis_y(0, "move") == 0.25; });
    wait("stick out of range is clamped", function() { a.raw("i" + string(a.revision) + ";move=5000,-99999"); }, function() { return phonecontroller_axis_x(0, "move") == 1 && phonecontroller_axis_y(0, "move") == -1; });
    still("nonsense changes nothing", function()
    {
        var _i = "i" + string(a.revision) + ";";
        a.raw(_i + "move=a,b");
        a.raw(_i + "move=1");
        a.raw(_i + "move=99999999999,0");
        a.raw(_i + "move=--5,0");
        a.raw(_i + "toString=1;constructor=1;__proto__=1;=1;a;;;");
        a.raw("i");
        a.raw("i;a=1");
        a.raw("i999;a=1");
        a.raw("");
    }, function() { return phonecontroller_axis_x(0, "move") == 1 && phonecontroller_axis_y(0, "move") == -1 && !phonecontroller_button_check(0, "a") && a.state == "joined"; });
    wait("set_layout: d-pad", function() { equal("set_layout", phonecontroller_set_layout(0, phonecontroller_layout_gamepad(["A", "B", "X", "Y"], true)), PhoneControllerError.Ok); },
        function() { return a.layout.controls[0].type == "dpad"; });
    wait("d-pad up and right", function() { a.dpad("dpad", 9); }, function() { return phonecontroller_button_check(0, "dpad_up") && phonecontroller_button_check(0, "dpad_right"); });
    now("d-pad axes", function() { check("axes", phonecontroller_axis_x(0, "dpad") == 1 && phonecontroller_axis_y(0, "dpad") == -1 && phonecontroller_button_check(0, "dpad") && !phonecontroller_button_check(0, "dpad_down")); });
    wait("d-pad let go", function() { a.dpad("dpad", 0); }, function() { return !phonecontroller_button_check(0, "dpad_up") && !phonecontroller_button_check(0, "dpad") && phonecontroller_axis_x(0, "dpad") == 0; });
    still("a phone cannot press dpad_up by name", function() { a.press("dpad_up"); }, function() { return !phonecontroller_button_check(0, "dpad_up"); });
    wait("a button held while the layout changes is let go", function() { watching(0, "x"); a.press("x"); }, function() { return watch.pressed == 1; });
    wait("(the layout changes)", function() { phonecontroller_set_layout(0, { controls: [{ type: "button", id: "x", x: 0, y: 0, w: 50, h: 50 }, { type: "touchpad", id: "pad", x: 50, y: 0, w: 50, h: 50 }] }); },
        function() { return watch.released == 1; });
    still("input for the old layout is ignored", function() { a.raw("i" + string(a.revision - 1) + ";x=1"); }, function() { return !phonecontroller_button_check(0, "x"); });
    wait("touchpad", function() { a.touch("pad", 0.2, 0.9); }, function() { return phonecontroller_button_check(0, "pad") && phonecontroller_axis_x(0, "pad") == 0.2 && phonecontroller_axis_y(0, "pad") == 0.9; });
    wait("touchpad let go keeps the place", function() { a.touch("pad", 0.3, 0.9, false); }, function() { return !phonecontroller_button_check(0, "pad") && phonecontroller_axis_x(0, "pad") == 0.3; });
    wait("set_control", function()
    {
        a.press("x");
        equal("set_control", phonecontroller_set_control(0, "x", { text: "Wait", color: #FF8000, enabled: false, id: "other" }), PhoneControllerError.Ok);
    }, function() { return array_length(a.changes) == 1; });
    still("a button that is off cannot be pressed", function() { a.press("x"); }, function()
    {
        var _m = a.changes[0];
        return !phonecontroller_button_check(0, "x") && _m.id == "x" && _m.c.text == "Wait" && _m.c.color == "#ff8000" && _m.c.enabled == false && !struct_exists(_m.c, "id");
    });
    wait("and works again when it is on", function() { phonecontroller_set_control(0, "x", { enabled: true }); a.release("x"); a.press("x"); }, function() { return phonecontroller_button_check(0, "x"); });
    now("bad changes and layouts", function()
    {
        equal("no such control", phonecontroller_set_control(0, "nope", { text: "a" }), PhoneControllerError.InvalidControl);
        equal("toString is not a control", phonecontroller_set_control(0, "toString", { text: "a" }), PhoneControllerError.InvalidControl);
        equal("bad width", phonecontroller_set_control(0, "x", { w: 0 }), PhoneControllerError.InvalidLayout);
        equal("changes must be a struct", phonecontroller_set_control(0, "x", 5), PhoneControllerError.InvalidArgument);
        var _bad = function(_name, _layout) { equal(_name, phonecontroller_set_layout(0, _layout), PhoneControllerError.InvalidLayout); };
        _bad("layout is not a struct", "gamepad");
        _bad("controls is not an array", { controls: 5 });
        _bad("id twice", { controls: [{ type: "button", id: "q", x: 0, y: 0, w: 9, h: 9 }, { type: "button", id: "q", x: 0, y: 0, w: 9, h: 9 }] });
        _bad("id with a space", { controls: [{ type: "button", id: "a b", x: 0, y: 0, w: 9, h: 9 }] });
        _bad("no size", { controls: [{ type: "button", id: "q", x: 0, y: 0 }] });
        _bad("no type", { controls: [{ id: "q", x: 0, y: 0, w: 9, h: 9 }] });
        _bad("image with a path", { controls: [{ type: "image", id: "q", image: "../a.png", x: 0, y: 0, w: 9, h: 9 }] });
        _bad("page with a path", { page: "/etc/passwd" });
        _bad("cards without ids", phonecontroller_layout_hand([{ text: "a" }]));
        _bad("65 controls", { controls: array_create_ext(65, function(_i) { return { type: "button", id: "n" + string(_i), x: 0, y: 0, w: 9, h: 9 }; }) });
        check("the good layout stayed", phonecontroller_button_check(0, "x"));
    });

    // =================================================================================================================
    suite = "more controls";
    wait("text", function() { phonecontroller_set_layout(0, phonecontroller_layout_text("Your word?", 10)); }, function() { return a.layout.controls[1].type == "text"; });
    wait("on_text", function() { a.write("text", "hello"); }, function() { return happened("text 0 text hello"); });
    now("get_text", function() { equal("get_text", phonecontroller_get_text(0, "text"), "hello"); });
    wait("a long text is cut", function() { a.write("text", "0123456789ABCDEF"); }, function() { return phonecontroller_get_text(0, "text") == "0123456789"; });
    wait("letters of other languages, no control characters", function() { a.write("text", "ñ\tÜ\nщ" + chr(0x202E) + chr(1) + "!"); }, function() { return phonecontroller_get_text(0, "text") == "ñ Ü щ!"; });
    still("text for something else is ignored", function() { events = []; a.write("question", "x"); a.write("nope", "x"); a.write("toString", "x"); a.raw("{\"t\":\"text\",\"r\":" + string(a.revision) + ",\"id\":\"text\",\"s\":5}"); },
        function() { return array_length(events) == 0; });
    wait("drawing", function() { phonecontroller_set_layout(0, phonecontroller_layout_drawing("Draw a cat")); }, function() { return a.layout.controls[1].type == "draw"; });
    wait("strokes arrive while drawing", function() { a.draw_stroke("draw", [0.1, 0.1, 0.5, 0.5, 1.5, -2], "#ff0000", 0.05); a.draw_stroke("draw", [0.2, 0.8], "javascript:", 99); },
        function() { return array_length(phonecontroller_get_drawing(0, "draw").strokes) == 2; });
    now("the strokes", function()
    {
        var _s = phonecontroller_get_drawing(0, "draw").strokes;
        equal("points, kept on the paper", _s[0].points, [0.1, 0.1, 0.5, 0.5, 1, 0]);
        equal("colour", _s[0].color, c_red);
        check("width", abs(_s[0].width - 0.05) < 0.001);
        check("bad colour and width are made safe", _s[1].color == c_black && _s[1].width <= 0.2);
    });
    wait("undo", function() { a.draw_action("draw", "undo"); }, function() { return array_length(phonecontroller_get_drawing(0, "draw").strokes) == 1; });
    wait("done", function() { a.draw_action("draw", "done"); }, function() { return happened("drawing 0 draw") && last_drawing.done; });
    still("bad strokes are ignored", function()
    {
        var _m = "{\"t\":\"draw\",\"r\":" + string(a.revision) + ",\"id\":\"draw\",\"o\":\"line\",\"k\":77,\"p\":";
        a.raw(_m + "[1]}");
        a.raw(_m + "[1,\"a\"]}");
        a.raw(_m + "5}");
        a.raw(_m + "[]}");
    }, function() { return array_length(phonecontroller_get_drawing(0, "draw").strokes) == 1; });
    wait("a reload of the page", function() { a.layout = undefined; a.drop(); }, function() { return a.state == "closed"; });
    wait("gets the drawing back", function() { a.connect(); }, function() { return array_length(a.strokes) == 1 && a.strokes[0].p[2] == 1000 && a.strokes[0].c == "#ff0000"; });
    wait("clear", function() { a.draw_action("draw", "clear"); }, function() { return array_length(phonecontroller_get_drawing(0, "draw").strokes) == 0 && !phonecontroller_get_drawing(0, "draw").done; });
    still("the same layout again does nothing", function() { phonecontroller_set_layout(0, phonecontroller_layout_drawing("Draw a cat")); a.layouts = 0; }, function() { return a.layouts == 0; });
    wait("unless it restarts", function() { phonecontroller_set_layout(0, phonecontroller_layout_drawing("Draw a cat"), true); }, function() { return a.layouts == 1; });
    wait("a hand of cards", function()
    {
        events = [];
        phonecontroller_set_layout(0, phonecontroller_layout_hand([{ id: "k1", text: "King" }, { id: "q2", text: "Queen" }, { id: "j3", text: "Jack" }, { id: "x", text: "No", enabled: false }], "Play", 2));
    }, function() { return a.layout.controls[1].type == "hand" && array_length(a.layout.controls[1].cards) == 4; });
    wait("on_cards", function() { a.play("hand", ["k1", "j3"]); }, function() { return times("cards 0 hand") == 1; });
    now("the cards", function() { equal("in the order picked", last_cards, ["k1", "j3"]); });
    still("cards that cannot be played", function()
    {
        a.play("hand", ["ace"]);             // not theirs
        a.play("hand", ["k1", "k1"]);        // twice
        a.play("hand", ["k1", "q2", "j3"]);  // too many
        a.play("hand", ["x"]);               // off
        a.play("hand", []);
        a.raw("{\"t\":\"card\",\"r\":" + string(a.revision) + ",\"id\":\"hand\",\"c\":\"k1\"}");
    }, function() { return times("cards 0 hand") == 1; });
    wait("a played card leaves the hand", function() { phonecontroller_set_control(0, "hand", { cards: [{ id: "q2", text: "Queen" }] }); }, function() { return array_length(array_last(a.changes).c[$ "cards"] ?? []) == 1; });
    still("and cannot be played again", function() { a.play("hand", ["k1"]); }, function() { return times("cards 0 hand") == 1; });

    // =================================================================================================================
    suite = "messages";
    wait("vibrate", function() { equal("vibrate", phonecontroller_vibrate(0, [100, 50, 99999]), PhoneControllerError.Ok); }, function() { return array_length(a.vibrations) > 0; });
    now("the pattern", function() { equal("limited to 2 seconds each", array_last(a.vibrations), [100, 50, 2000]); });
    wait("show_message", function() { phonecontroller_show_message(0, "Your turn"); }, function() { return array_contains(a.toasts, "Your turn"); });
    wait("send", function() { phonecontroller_send(0, "quiz", { n: 5, list: ["a", "ñ"] }); }, function() { return array_length(a.messages) > 0; });
    now("what arrived", function() { var _m = array_last(a.messages); check("name and data", _m[0] == "quiz" && _m[1].n == 5 && _m[1].list[1] == "ñ"); });
    wait("on_message", function() { a.send("answer", { choice: 3, why: "because" }); }, function() { return happened("message 0 answer"); });
    now("its data", function() { check("data", last_data.choice == 3 && last_data.why == "because"); });
    wait("rename from the phone", function() { a.rename("  Ana Maria  "); }, function() { return happened("rename 0 Ana Maria") && a.name == "Ana Maria"; });
    still("an empty name is refused", function() { a.rename("   "); }, function() { return phonecontroller_get_name(0) == "Ana Maria"; });
    wait("set_name and set_color", function() { phonecontroller_set_name(0, "Boss"); phonecontroller_set_color(0, #0080FF); }, function() { return a.name == "Boss" && a.color == "#0080ff"; });

    // =================================================================================================================
    suite = "joining";
    wait("joining late gets the layout of everybody", function()
    {
        phonecontroller_set_layout(PHONECONTROLLER_ALL, phonecontroller_layout_buzzer("NOW"));
        b = phonecontroller_sim_create({ name: "A name that is much longer than sixteen", features: { vibrate: false } });
    }, function() { return b.layout != undefined && a.layout.controls[0].id == "buzz"; });
    now("the second player", function()
    {
        equal("slot", b.player, 1);
        equal("a long name is cut", phonecontroller_get_name(1), "A name that is m");
        equal("layout", b.layout.controls[0].text, "NOW");
        equal("a phone that cannot vibrate", phonecontroller_vibrate(1, 50), PhoneControllerError.Unsupported);
        equal("get_players", phonecontroller_get_players(), [0, 1]);
    });
    wait("no name", function() { c = phonecontroller_sim_create({ name: "" }); d = phonecontroller_sim_create({ name: "Dan" }); }, function() { return c.layout != undefined && d.layout != undefined; });
    now("gets one", function() { equal("name", c.name, "Player " + string(c.player + 1)); });
    wait("full", function() { e = phonecontroller_sim_create(); }, function() { return e.state == "closed"; });
    now("full: the reason", function() { equal("close code", e.close_code, 4002); });
    wait("private: only one phone gets the cards", function()
    {
        phonecontroller_set_layout(0, phonecontroller_layout_hand([{ id: "secret", text: "Secret" }]));
    }, function() { return array_last(a.layout.controls).type == "hand"; });
    still("the others don't", function() {}, function() { return string_pos("secret", json_stringify(b.layout) + json_stringify(c.layout) + json_stringify(d.layout)) == 0; });
    wait("leaving frees the slot", function() { b.leave(); }, function() { return happened("leave 1") && b.state == "closed" && !phonecontroller_player_exists(1); });
    still("and is not a lost connection", function() {}, function() { return !happened("disconnect 1"); }, 50);
    wait("wrong code", function() { b = phonecontroller_sim_create({ code: "NOPE" }); }, function() { return b.state == "closed"; });
    now("wrong code: the reason", function() { equal("close code", b.close_code, 4001); });
    wait("no new players", function() { phonecontroller_set_join_open(false); b = phonecontroller_sim_create(); }, function() { return b.state == "closed"; });
    now("no new players: the reason", function() { equal("close code", b.close_code, 4004); phonecontroller_set_join_open(true); });
    wait("a page of another version", function() { b = phonecontroller_sim_create({ version: 99 }); }, function() { return b.state == "closed"; });
    now("another version: the reason", function() { equal("close code", b.close_code, 4006); });
    wait("an id that is not one", function() { b = phonecontroller_sim_create({ id: "x" }); }, function() { return b.state == "closed"; });
    now("bad id: the reason", function() { equal("close code", b.close_code, 4003); });
    wait("the freed slot is used again", function() { b = phonecontroller_sim_create({ name: "Bea" }); }, function() { return b.layout != undefined; });
    now("same slot", function() { equal("slot", b.player, 1); equal("a new player has no old data", struct_names_count(pl(1).data), 0); });
    wait("kick", function() { events = []; equal("kick", phonecontroller_kick(1), PhoneControllerError.Ok); }, function() { return b.state == "closed"; });
    now("kick: the reason", function() { equal("close code", b.close_code, 4007); check("on_leave", happened("leave 1") && !happened("disconnect 1")); });
    wait("a kicked phone may come back", function() { b.connect(); }, function() { return b.state == "joined"; });
    wait("a banned one", function() { phonecontroller_kick(b.player, true); }, function() { return b.state == "closed"; });
    wait("may not", function() { b.connect(); }, function() { return b.state == "closed" && b.close_code == 4007; });
    wait("Bea again, on a new phone", function() { b = phonecontroller_sim_create({ name: "Bea" }); }, function() { return b.layout != undefined; });

    // =================================================================================================================
    suite = "lost phones";
    wait("holding a button and a stick", function() { phonecontroller_set_layout(0, phonecontroller_layout_gamepad()); }, function() { return a.layout.controls[0].type == "stick"; });
    wait("(held)", function() { a.press("a"); a.stick("move", 1, 0); }, function() { return phonecontroller_button_check(0, "a") && phonecontroller_axis_x(0, "move") == 1; });
    wait("the network drops", function() { events = []; watching(0, "a"); a.drop(); }, function() { return happened("disconnect 0"); });
    wait("everything is let go", function() {}, function() { return watch.released == 1 && !phonecontroller_button_check(0, "a") && phonecontroller_axis_x(0, "move") == 0; });
    now("the player waits", function()
    {
        check("still there", phonecontroller_player_exists(0) && !phonecontroller_is_connected(0) && phonecontroller_get_name(0) == "Boss");
        equal("talking to a lost phone", phonecontroller_vibrate(0, 10), PhoneControllerError.NotConnected);
        equal("a layout for a lost phone is kept", phonecontroller_set_layout(0, phonecontroller_layout_choices("Which?", ["one", "two"])), PhoneControllerError.Ok);
        phonecontroller_set_control(0, "choice1", { text: "TWO" });
        a.layout = undefined;
    });
    wait("the phone comes back", function() { a.connect(); }, function() { return a.layout != undefined; });
    now("to the same place", function()
    {
        equal("slot", a.player, 0);
        check("on_reconnect, not on_join", happened("reconnect 0") && !happened("join 0"));
        equal("its data", pl(0).data.gold, 7);
        equal("its name", a.name, "Boss");
        equal("the layout it missed, with the change", a.layout.controls[2].text, "TWO");
    });
    wait("it works", function() { watching(0, "choice1"); a.tap("choice1"); }, function() { return watch.pressed == 1; });
    wait("a second tab takes over", function() { events = []; e = phonecontroller_sim_create({ id: a.token }); }, function() { return e.layout != undefined && a.state == "closed"; });
    now("the old one is told", function() { equal("close code", a.close_code, 4009); equal("same player", e.player, 0); check("nobody was lost", !happened("disconnect 0") && phonecontroller_is_connected(0)); });
    wait("and back", function() { a.connect(); }, function() { return a.state == "joined" && e.state == "closed"; });
    wait("a locked phone stops answering", function() { events = []; a.frozen = true; }, function() { return happened("disconnect 0"); }, 6000);
    now("only that one", function() { check("the others stay", array_length(events) == 1 && phonecontroller_is_connected(1), events); });
    wait("and comes back when it wakes up", function() { a.frozen = false; a.connect(); }, function() { return happened("reconnect 0") && a.state == "joined"; });
    still("the game freezes for 4 seconds: nobody is lost", function() { events = []; var _t = current_time; while (current_time - _t < 4000) {} }, function() { return array_length(events) == 0 && phonecontroller_player_count() == 4; }, 1500);
    wait("latency is measured", function() {}, function() { return pl(1).latency > 0 && pl(1).latency < 5000; });

    // =================================================================================================================
    suite = "hostile";
    still("broken messages", function()
    {
        events = [];
        var _list = ["{", "{}", "{\"t\":5}", "{\"t\":\"toString\"}", "{\"t\":\"msg\"}", "{\"t\":\"name\"}", "[1,2]", "null", "p", "pxyz", "p999999", "k1", "hello", "{\"t\":\"hello\",\"v\":1}", "{\"t\":\"draw\",\"o\":\"line\"}",
                     "{\"t\":\"card\",\"r\":null}", "\\u0000", string_repeat("{\"a\":", 3000), string_repeat("[", 10000)];
        for (var _i = 0; _i < array_length(_list); _i++) a.raw(_list[_i]);
        var _b = buffer_create(100, buffer_fixed, 1);
        uws_send(a.connection, _b, 0, 100, true);
        buffer_delete(_b);
    }, function() { return a.state == "joined" && array_length(events) == 0; });
    wait("a message that is too big", function() { a.raw("{\"t\":\"msg\",\"n\":\"" + string_repeat("x", 20000) + "\"}"); }, function() { return a.state == "closed" && happened("disconnect 0"); });
    now("too big: the reason", function() { log("INFO close code " + string(a.close_code)); });
    wait("the phone comes back", function() { a.connect(); }, function() { return a.state == "joined"; });
    wait("a flood of messages", function() { repeat (1500) a.raw("i1"); }, function() { return a.state == "closed"; });
    now("flood: the reason", function() { equal("close code", a.close_code, 4008); check("the others stay", phonecontroller_is_connected(1) && phonecontroller_is_connected(2) && phonecontroller_is_connected(3)); });
    wait("the phone comes back again", function() { a.connect(); }, function() { return a.state == "joined"; });
    still("a normal busy phone is left alone", function() { events = []; repeat (300) a.stick("move", random(1), 0); }, function() { return a.state == "joined"; });
    wait("a connection that says nothing is cut", function() { e = phonecontroller_sim_create({ silent: true }); }, function() { return e.state == "closed"; }, 6000);
    wait("another web site's page", function() { e = phonecontroller_sim_create({ headers: "Origin: http://evil.example" }); }, function() { return e.state == "closed"; });
    now("another site: the reason", function() { equal("close code", e.close_code, 4003); });
    now("which addresses are local", function()
    {
        var _yes = ["127.0.0.1", "10.1.2.3", "192.168.1.5", "172.16.0.1", "172.31.255.1", "169.254.1.1", "::1", "fe80::1", "fd00::5"], _no = ["8.8.8.8", "172.32.0.1", "192.169.1.1", "11.0.0.1", "2001:db8::1", "", "x", "10.1", "010.1.1.1x"];
        check("local", array_all(_yes, function(_x) { return __phonecontroller_is_local(_x); }));
        check("not local", !array_any(_no, function(_x) { return __phonecontroller_is_local(_x); }));
        var _good = ["192.168.1.5:8321", "localhost:8321", "my-pc", "my-pc.local:8321", "[fe80::1]:8321"], _bad = ["evil.example", "evil.example:8321", "192.168.1.5.evil.example", ""];
        check("host names", array_all(_good, function(_x) { return __phonecontroller_good_host(_x); }));
        check("other sites' names", !array_any(_bad, function(_x) { return __phonecontroller_good_host(_x); }));
    });
    wait("ten wrong codes", function() { phonecontroller_kick(3); many = []; repeat (10) array_push(many, phonecontroller_sim_create({ code: "WRNG" })); }, function() { return array_all(many, function(_x) { return _x.state == "closed"; }); });
    wait("lock that address out", function() { e = phonecontroller_sim_create(); }, function() { return e.state == "closed"; });
    now("locked out: the reason", function() { equal("close code, with the right code", e.close_code, 4005); });
    wait("but players can still come back", function() { a.drop(); }, function() { return a.state == "closed"; });
    wait("(back)", function() { a.connect(); }, function() { return a.state == "joined"; });

    // =================================================================================================================
    suite = "web server";
    wait("the page", function() { http("/"); }, function() { return got("200"); });
    now("its headers", function()
    {
        check("HTML", head("content-type: text/html") && string_pos("<!DOCTYPE html>", reply) > 0);
        check("security headers", head("content-security-policy: default-src 'self'") && head("nosniff") && head("frame-ancestors 'self'"));
    });
    wait("the page with the code in the address", function() { http("/PLAY7"); }, function() { return got("200"); });
    wait("/info", function() { http("/info"); }, function() { return got("200") && string_pos("}", reply) > 0; });
    now("what it says", function() { check("name and no code", string_pos("Test \\\"<b>\\\" game", reply) > 0 && string_pos("PLAY7", reply) == 0); });
    wait("the script", function() { http("/controller.js"); }, function() { return got("200") && head("text/javascript"); });
    wait("the style", function() { http("/controller.css"); }, function() { return got("200") && head("text/css"); });
    wait("nothing else", function() { http("/options.ini"); }, function() { return got("404"); });
    wait("no way up", function() { http("/../../../../etc/passwd"); }, function() { return got("404"); });
    wait("no way up, encoded", function() { http("/%2e%2e/%2e%2e/options.ini"); }, function() { return got("404"); });
    wait("no way up from files", function() { http("/files/../controller.js"); }, function() { return got("404"); });
    wait("no way up with backslashes", function() { http("/files/..\\..\\options.ini"); }, function() { return got("404"); });
    wait("toString is not a file", function() { http("/files/toString"); }, function() { return got("404"); });
    wait("the demo's font is not served", function() { http("/notosans_bold.ttf"); }, function() { return got("404"); });
    wait("POST", function() { http("/", "POST", undefined, "Content-Length: 0\r\n"); }, function() { return got("405"); });
    wait("the name of another site (DNS rebinding)", function() { http("/info", "GET", "evil.example"); }, function() { return got("403"); });
    wait("serve_text", function() { equal("serve_text", phonecontroller_serve_text("hello.txt", "Hi there"), PhoneControllerError.Ok); http("/files/hello.txt"); }, function() { return got("200") && string_pos("Hi there", reply) > 0; });
    wait("serve_file", function() { equal("serve_file", phonecontroller_serve_file("wheel.html", "demo_wheel.html"), PhoneControllerError.Ok); http("/files/wheel.html"); },
        function() { return got("200") && string_pos("</html>", reply) > 0 && head("text/html"); });
    wait("serve_sprite", function()
    {
        var _s = surface_create(32, 32);
        surface_set_target(_s);
        draw_clear(c_lime);
        surface_reset_target();
        var _sprite = sprite_create_from_surface(_s, 0, 0, 32, 32, false, false, 0, 0);
        surface_free(_s);
        equal("serve_sprite", phonecontroller_serve_sprite("green.png", _sprite), PhoneControllerError.Ok);
        sprite_delete(_sprite);
        http("/files/green.png");
    }, function() { return got("200") && head("image/png") && string_pos("PNG", reply) > 0 && string_pos("IEND", reply) > 0; });
    now("files that cannot be served", function()
    {
        equal("a missing file", phonecontroller_serve_file("a.png", "nope.png"), PhoneControllerError.FilesMissing);
        equal("a name with a path", phonecontroller_serve_file("../a.png", "demo_wheel.html"), PhoneControllerError.InvalidArgument);
        equal("a hidden name", phonecontroller_serve_text(".htaccess", "x"), PhoneControllerError.InvalidArgument);
        equal("a sprite without .png", phonecontroller_serve_sprite("a.jpg", 0), PhoneControllerError.InvalidArgument);
    });

    // =================================================================================================================
    suite = "drawing";
    wait("the QR and a drawing on a surface", function()
    {
        on_draw = function()
        {
            var _s = surface_create(400, 400), _code = qrcode_create(phonecontroller_get_url());
            surface_set_target(_s);
            draw_clear(c_gray);
            phonecontroller_draw_qr(0, 0, 400);
            surface_reset_target();
            if (phonecontroller_get_url() != "")
            {
                var _cell = floor(400 / (_code.size + 8)), _left = floor((400 - _cell * _code.size) / 2), _wrong = 0, _pixels = buffer_create(400 * 400 * 4, buffer_fixed, 1);
                buffer_get_surface(_pixels, _s, 0);
                for (var _y = 0; _y < 400; _y++) for (var _x = 0; _x < 400; _x++)
                    if ((buffer_peek(_pixels, (_y * 400 + _x) * 4, buffer_u8) < 128) != qrcode_get_module(_code, floor((_x - _left) / _cell), floor((_y - _left) / _cell))) _wrong++;
                buffer_delete(_pixels);
                equal("every pixel of the QR is right, also its white border", _wrong, 0);
                surface_save(_s, "gmphone_autotest_qr.png");
            }
            phonecontroller_set_qr(undefined);
            draw_set_font(global.ui_font);
            surface_set_target(_s);
            phonecontroller_draw_qr(0, 0, 400);
            surface_reset_target();
            surface_save(_s, "gmphone_autotest_qr_text.png");
            phonecontroller_set_qr(phone_make_qr);
            surface_set_target(_s);
            draw_clear(c_white);
            phonecontroller_draw_drawing({ strokes: [{ color: c_red, width: 0.1, points: [0, 0, 1, 1] }], aspect: 2, done: true, points: 4 }, 0, 0, 400, 400);
            phonecontroller_draw_drawing(undefined, 0, 0, 400, 400);
            surface_reset_target();
            check("a drawing keeps its proportions", surface_getpixel(_s, 200, 200) == c_red && surface_getpixel(_s, 40, 120) == c_red && surface_getpixel(_s, 200, 80) == c_white && surface_getpixel(_s, 390, 390) == c_white);
            surface_free(_s);
        };
    }, function() { return on_draw == undefined; });
    wait("too many requests from one address", function() { __phonecontroller_guest(__phonecontroller(), "127.0.0.1").asks = -120; http("/info"); }, function() { return got("429"); });
    wait("only for a while", function() {}, function() { if (reply != "" && !got("200")) http("/info"); return got("200"); }, 5000);

    // =================================================================================================================
    suite = "stop";
    wait("the phones are told", function() { events = []; equal("stop", phonecontroller_stop(), PhoneControllerError.Ok); }, function() { return a.state == "closed" && b.state == "closed" && c.state == "closed"; });
    now("the end", function()
    {
        equal("close code", a.close_code, 4010);
        check("nothing is left", !phonecontroller_is_running() && phonecontroller_player_count() == 0 && array_length(events) == 0 && !phonecontroller_button_check(0, "a"));
        equal("starting again", open({ max_players: 2, code: "", reconnect_time: 1, allow_rename: false, port: 8431 }), PhoneControllerError.Ok);
        equal("no code", phonecontroller_get_code(), "");
    });
    wait("join without a code", function() { a = phonecontroller_sim_create({ name: "Ana" }); }, function() { return a.layout != undefined; });
    wait("a lost phone", function() { a.rename("Other"); a.drop(); }, function() { return happened("disconnect 0"); });
    wait("gives up its place after reconnect_time", function() {}, function() { return happened("leave 0") && !phonecontroller_player_exists(0); });
    now("renaming was off", function() { check("no on_rename", !happened("rename 0 Other")); phonecontroller_stop(); });
    now("stop inside a callback", function()
    {
        phonecontroller_start({ port: 8441, on_join: function(_i) { phonecontroller_stop(); } });
        a = phonecontroller_sim_create();
    });
    wait("is fine", function() {}, function() { return a.state == "closed" && !phonecontroller_is_running(); });

    // =================================================================================================================
    suite = "64 phones";
    wait("all join", function()
    {
        open({ max_players: 64, port: 8451 });
        many = [];
        for (var _i = 0; _i < 64; _i++) array_push(many, phonecontroller_sim_create({ name: "P" + string(_i) }));
    }, function() { return array_all(many, function(_x) { return _x.layout != undefined; }); }, 10000);
    now("(count)", function() { worst = 0; many_pressed = 0; taps = 0; frames = 0; equal("64 players", phonecontroller_player_count(), 64); });
    wait("all play for 3 seconds at 60 messages a second", function() {}, function()
    {
        for (var _i = 0; _i < 64; _i++)
        {
            var _s = many[_i];
            _s.stick("move", dcos(frames * 6), dsin(frames * 6));
            if (current_time - began < 3000 && frames mod 20 == _i mod 20) { _s.tap("a"); taps++; }
            if (phonecontroller_button_check_pressed(_s.player, "a")) many_pressed++;
        }
        return current_time - began > 3500;
    }, 8000);
    now("(result)", function()
    {
        equal("every one of " + string(taps) + " taps was one press", many_pressed, taps);
        check("every stick moved", array_all(many, function(_x) { return point_distance(0, 0, phonecontroller_axis_x(_x.player, "move"), phonecontroller_axis_y(_x.player, "move")) > 0.9; }));
        check("nobody was lost", array_length(array_filter(events, function(_x) { return string_pos("disconnect", _x) == 1; })) == 0);
        var _c = __phonecontroller().conns[? pl(0).connection], _e = { server: __phonecontroller().server, connection: pl(0).connection, binary: false, size: 20, text: "i" + string(pl(0).revision) + ";move=500,-300" };
        _c.messages = 100000;
        _c.bytes = 10000000;
        var _t = get_timer();
        repeat (2000) __phonecontroller_on_message(_e);
        var _one = (get_timer() - _t) / 2000;
        _t = get_timer();
        repeat (200) __phonecontroller_tick();
        log("INFO the library's own work: " + string(_one) + " microseconds per input message, " + string((get_timer() - _t) / 200) + " per frame for 64 phones");
        log("INFO with 64 phones, the pretend phones' own work included: " + string(frames / 3.5) + " fps, slowest frame " + string(worst / 1000) + " ms");
        phonecontroller_stop();
    });

    // =================================================================================================================
    suite = "demo";
    wait("a party with 8 bots", function() { room_goto(rm_phone_party); }, function() { return instance_exists(obj_phone_party) && phonecontroller_is_running(); });
    wait("from the lobby to the podium", function() { repeat (8) obj_phone_party.party.add_bot(); }, function()
    {
        var _p = obj_phone_party.party;
        if (_p.passed > ((_p.phase == "sumo") ? 1.5 : (string_ends_with(_p.phase, "_end") ? 0.5 : 0.1)) && !struct_exists(shots, _p.phase)) shot(_p.phase);
        return _p.phase == "podium" && struct_exists(shots, "podium");
    }, 120000);
    now("who won", function()
    {
        var _r = obj_phone_party.party.ranking();
        equal("8 players in the ranking", array_length(_r), 8);
        check("somebody has points", pl(_r[0]).data.points > 0 && pl(_r[0]).data.points >= pl(_r[7]).data.points, pl(_r[0]).data.points);
        equal("12 screens", struct_names_count(obj_phone_party.party.shown), 12);   // a very slow machine has no time to photograph them all
    });
    wait("play again", function() { obj_phone_party.party.bots[0].tap("again"); }, function() { return obj_phone_party.party.phase == "lobby"; });
    wait("everybody leaves", function() { var _all = obj_phone_party.party.bots; for (var _i = 0; _i < array_length(_all); _i++) _all[_i].leave(); }, function() { return phonecontroller_player_count() == 0; });
    wait("the controller test", function() { room_goto(rm_phone_tester); }, function() { return instance_exists(obj_phone_tester) && phonecontroller_is_running(); });
    wait("two phones", function() { a = phonecontroller_sim_create({ name: "Ana" }); b = phonecontroller_sim_create({ name: "Bob", features: { vibrate: true, tilt: true } }); }, function() { return a.layout != undefined && b.layout != undefined; });
    var _me = self;   // inside a struct literal "self" is the new struct
    for (var _i = 0; _i < 9; _i++)
    {
        wait("layout " + string(_i), method({ t: _me, n: _i }, function() { t.a.layout = undefined; with (obj_phone_tester) show_page(other.n); if (n == 0) phonecontroller_set_layout(PHONECONTROLLER_ALL, obj_phone_tester.pages[0][1], true); }),
             function() { return a.layout != undefined; });
        still("input on it", function()
        {
            a.stick("move", 0.7, -0.4);
            a.press("a");
            a.dpad("dpad", 5);
            a.press("buzz");
            a.press("choice1");
            a.write("text", "Soup");
            a.draw_stroke("draw", [0.2, 0.2, 0.8, 0.2, 0.5, 0.8, 0.2, 0.2], "#2b6fd6", 0.04);
            a.play("hand", ["sun", "wind"]);
            a.touch("pad", 0.25, 0.75);
            a.raw("i" + string(a.revision) + ";tilt=300,-200");
            b.raw("i" + string(b.revision) + ";tilt=300,-200");
            a.send("wheel", 45);
        }, method({ t: _me, n: _i }, function() { t.shot("test" + string(n)); return t.a.state == "joined"; }), 200);
    }
    now("what it read", function()
    {
        check("text and cards were reported", array_contains(obj_phone_tester.log, "Ana wrote: Soup") && array_contains(obj_phone_tester.log, "Ana played: sun, wind"), obj_phone_tester.log);
        equal("the wheel of the own page", obj_phone_tester.wheel[a.player], 45);
    });
    static _pages = ["Ice", "Aquarium", "Sixty-four"];
    for (var _i = 0; _i < 3; _i++)
        wait("the page " + _pages[_i] + " with its pretend phones", method({ n: _i }, function() { phone_show_open(n); }), method({ t: _me, n: _i }, function()
        {
            if (!instance_exists(obj_phone_show) || obj_phone_show.show.scene_nr != n || !obj_phone_show.show.all_ready() || obj_phone_show.show.clock < 1.5) return false;
            if (!struct_exists(t.shots, "show" + string(n))) t.shot("show" + string(n));
            return true;
        }), 60000);
    now("the shaders of those pages", function()
    {
        check("shd_phone_world compiled", shader_is_compiled(shd_phone_world));
        check("shd_phone_glow compiled", shader_is_compiled(shd_phone_glow));
    });
    many_pressed = 0;

    // =================================================================================================================
    static shot = function(_name)
    {
        struct_set(shots, _name, true);
        next_shot = _name;
    };
    next_shot = "";
    after_shot = false;

    static step = function()
    {
        frames++;
        began_steps++;
        var _t = get_timer();
        worst = max(worst, _t - frame_at);
        frame_at = _t;
        if (finished) return;
        if (watch != undefined)
        {
            if (phonecontroller_button_check_pressed(watch.player, watch.control)) watch.pressed++;
            if (phonecontroller_button_check_released(watch.player, watch.control)) watch.released++;
            if (phonecontroller_button_check(watch.player, watch.control)) watch.held++;
        }
        repeat (50)   // several quick steps may fit in one frame
        {
            if (next_shot != "") return;   // the screen must still show it
            if (after_shot) { after_shot = false; if (!next()) return; }
            if (index < 0) { if (!next()) return; }
            var _s = steps[index];
            if (_s.till != undefined)
            {
                if (!_s.quiet)
                {
                    if (careful(_s.till)) check(_s.name, true);
                    else if (current_time - began > _s.ms && began_steps > _s.ms * 0.06) check(_s.name, false, "nothing after " + string(_s.ms) + " ms. Events: " + string(events));
                    else return;
                }
                else
                {
                    if (current_time - began < _s.ms) return;
                    check(_s.name, careful(_s.till));
                }
            }
            if (next_shot != "") { after_shot = true; return; }
            if (!next()) return;
        }
    };
    static next = function()
    {
        index++;
        if (index >= array_length(steps))
        {
            finished = true;
            phonecontroller_stop();
            log("done pass=" + string(pass) + " fail=" + string(fail));
            game_end();
            return false;
        }
        var _s = steps[index];
        suite = _s.suite;
        began = current_time;
        began_steps = 0;
        careful(_s.run);
        return true;
    };
    /// An error in a step is one FAIL, not the end
    static careful = function(_f)
    {
        try { return _f() ?? false; }
        catch (_x) { error_text = _x.message; return false; }
    };
    static draw = function()
    {
        if (on_draw != undefined) { var _f = on_draw; on_draw = undefined; _f(); }
        if (next_shot == "") return;
        screen_save("gmphone_autotest_" + next_shot + ".png");
        next_shot = "";
    };

    if (file_exists("gmphone_autotest_log.txt")) file_delete("gmphone_autotest_log.txt");
    log("GMPhoneController " + PHONECONTROLLER_VERSION + " autotest, os_type " + string(os_type));
    exception_unhandled_handler(function(_x)
    {
        log("FAIL unhandled exception in step " + string(index) + ": " + string(_x.longMessage));
        log("done pass=" + string(pass) + " fail=" + string(fail + 1));
        return 1;
    });
}
