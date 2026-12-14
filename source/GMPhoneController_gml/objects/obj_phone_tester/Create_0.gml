// Every control and what the game reads from it. Left and right change what the phones show
log = [];
say = function(_text) { array_insert(log, 0, _text); array_resize(log, min(array_length(log), 9)); };
wheel = array_create(8, 0);
named = function(_i) { return phonecontroller_get_name(_i); };

// functions made here run in this instance
joined = function(_i) { say(named(_i) + " joined"); };
left = function(_i) { say("Player " + string(_i + 1) + " left"); };
lost = function(_i) { say(named(_i) + ": phone lost"); };
back = function(_i) { say(named(_i) + " is back"); };
renamed = function(_i, _name) { say("Player " + string(_i + 1) + " is now " + _name); };
wrote = function(_i, _control, _text) { say(named(_i) + " wrote: " + _text); };
played = function(_i, _control, _cards) { say(named(_i) + " played: " + string_join_ext(", ", _cards)); };
drew = function(_i, _control, _drawing) { say(named(_i) + " finished a drawing"); };
serving = environment_get_variable("GMPHONE_SERVE") == "1";   // a test of the page is driving the game: see scr_phone_autotest
message = function(_i, _name, _data)
{
    if (_name == "wheel" && is_numeric(_data)) wheel[_i] = _data;
    if (!serving) return;
    if (_name == "page") show_page(_data);
    if (_name == "do") serve_command(_i, _data);
};
serve_command = function(_i, _what)
{
    switch (_what)
    {
        case "vibrate": phonecontroller_vibrate(_i, [30, 20, 30]); break;
        case "toast": phonecontroller_show_message(_i, "Hello from the game"); break;
        case "color": phonecontroller_set_color(_i, #8040C0); break;
        case "off": phonecontroller_set_control(_i, "a", { enabled: false }); break;
        case "on": phonecontroller_set_control(_i, "a", { enabled: true, text: "GO" }); break;
        case "sprite": phonecontroller_set_layout(_i, { controls: [{ type: "button", id: "a", image: "wheel.png", x: 5, y: 5, w: 40, h: 90 }, { type: "image", id: "pic", image: "wheel.png", x: 55, y: 5, w: 40, h: 90 }] }); break;
        case "kick": phonecontroller_kick(_i); break;
        case "state":
            // what the game reads from this phone, for the test to compare
            var _p = phonecontroller_get_player(_i), _out = { name: _p.name, latency: _p.latency, tilt_x: phonecontroller_axis_x(_i, "tilt"), tilt_y: phonecontroller_axis_y(_i, "tilt"), can_vibrate: _p.can_vibrate, can_tilt: _p.can_tilt, wheel: wheel[_i], log: log, controls: {} };
            for (var _c = 0; _c < array_length(_p.layout.controls); _c++)
            {
                var _id = _p.layout.controls[_c].id, _d = phonecontroller_get_drawing(_i, _id);
                struct_set(_out.controls, _id, { down: phonecontroller_button_check(_i, _id), x: phonecontroller_axis_x(_i, _id), y: phonecontroller_axis_y(_i, _id), text: phonecontroller_get_text(_i, _id),
                                                 presses: struct_exists(presses, _id) ? struct_get(presses, _id) : 0, strokes: (_d == undefined) ? 0 : array_length(_d.strokes) });
            }
            phonecontroller_send(_i, "state", _out);
            break;
        case "quit": phonecontroller_stop(); game_end(); break;
    }
};
presses = {};
phonecontroller_start({ game_name: "Controller test", code: serving ? "TEST" : "auto", on_join: joined, on_leave: left, on_disconnect: lost, on_reconnect: back, on_rename: renamed,
                        on_text: wrote, on_cards: played, on_drawing: drew, on_message: message });
phonecontroller_serve_file("wheel.html", "demo_wheel.html");
if (serving)
{
    var _s = surface_create(64, 64);
    surface_set_target(_s);
    draw_clear_alpha(c_black, 0);
    draw_circle_color(32, 32, 28, c_yellow, c_red, false);
    surface_reset_target();
    var _sprite = sprite_create_from_surface(_s, 0, 0, 64, 64, false, false, 0, 0);
    phonecontroller_serve_sprite("wheel.png", _sprite);
    sprite_delete(_sprite);
    surface_free(_s);
}

var _cards = [{ id: "sun", text: "Sun", note: "+3", color: #FFE08A }, { id: "rain", text: "Rain", note: "-1", color: #8FD3FF }, { id: "wind", text: "Wind", note: "swap", color: #A9E5A0 },
              { id: "snow", text: "Snow", note: "not now", color: c_white, enabled: false }];
pages = [
    ["Stick and buttons", phonecontroller_layout_gamepad()],
    ["D-pad and four buttons", phonecontroller_layout_gamepad(["A", "B", "X", "Y"], true)],
    ["Buzzer", phonecontroller_layout_buzzer()],
    ["Choices", phonecontroller_layout_choices("Which one floats?", ["A stone", "A duck", "A spoon", "A cork"])],
    ["Text", phonecontroller_layout_text("What's for dinner?")],
    ["Drawing", phonecontroller_layout_drawing("Draw a cat")],
    ["Cards, up to two", phonecontroller_layout_hand(_cards, "Pick up to two", 2)],
    ["Touchpad and tilt", { tilt: true, controls: [{ type: "touchpad", id: "pad", x: 5, y: 5, w: 90, h: 70 }, { type: "label", id: "note", text: "Tilt needs an HTTPS page", x: 5, y: 78, w: 90, h: 18 }] }],
    ["A page of your own", { page: "wheel.html" }]
];
page = 0;
show_page = function(_page)
{
    page = (_page + array_length(pages)) mod array_length(pages);
    phonecontroller_set_layout(PHONECONTROLLER_ALL, pages[page][1]);
};
show_page(0);
