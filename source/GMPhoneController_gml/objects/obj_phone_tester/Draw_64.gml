draw_clear(UI_BACK);
ui_text(30, 40, "Controller test: " + pages[page][0], 36);
ui_text(30, 80, "Left / Right: next layout    V: vibrate    M: message    T: back to the party", 20, UI_DIM);
draw_set_font(global.ui_font);
phonecontroller_draw_qr(1030, 20, 220);
ui_text(1140, 262, phonecontroller_get_short_address() + "   " + phonecontroller_get_code(), 22, #FFB27A, 0.5, 240);
for (var _k = 0; _k < array_length(log); _k++) ui_text(1030, 300 + _k * 26, log[_k], 18, UI_DIM, 0, 235);

var _all = phonecontroller_get_players();
for (var _k = 0; _k < array_length(_all); _k++)
{
    var _i = _all[_k], _p = phonecontroller_get_player(_i), _x = 30 + (_k mod 2) * 495, _y = 110 + (_k div 2) * 150;
    ui_box(_x, _y, 485, 140, UI_PANEL);
    ui_player(_x + 10, _y + 24, _i, 26, 250);
    ui_text(_x + 472, _y + 24, _p.connected ? string(round(_p.latency)) + " ms" : "lost", 20, UI_DIM, 1);
    if (_p.layout == undefined) continue;
    var _cx = _x + 14, _list = _p.layout.controls;
    for (var _c = 0; _c < array_length(_list); _c++)
    {
        var _id = _list[_c].id, _type = _list[_c].type;
        if (_type == "button")
        {
            ui_box(_cx, _y + 56, 54, 54, phonecontroller_button_check(_i, _id) ? #2FA84F : UI_BACK, 12);
            ui_text(_cx + 27, _y + 83, string_replace(_id, "choice", ""), 20, UI_TEXT, 0.5, 48);
            _cx += 62;
        }
        else if (_type == "stick" || _type == "dpad" || _type == "touchpad")
        {
            var _ax = phonecontroller_axis_x(_i, _id), _ay = phonecontroller_axis_y(_i, _id), _pad = _type == "touchpad";
            ui_box(_cx, _y + 46, 84, 84, UI_BACK, 12);
            draw_set_color(phonecontroller_button_check(_i, _id) ? #2FA84F : UI_TEXT);
            draw_circle(_cx + 42 + (_pad ? _ax * 2 - 1 : _ax) * 34, _y + 88 + (_pad ? _ay * 2 - 1 : _ay) * 34, 7, false);
            ui_text(_cx + 94, _y + 74, string_format(_ax, 1, 2), 20, UI_DIM);
            ui_text(_cx + 94, _y + 100, string_format(_ay, 1, 2), 20, UI_DIM);
            _cx += 160;
        }
        else if (_type == "text") ui_text(_cx, _y + 84, "\"" + phonecontroller_get_text(_i, _id) + "\"", 26, UI_TEXT, 0, 440);
        else if (_type == "draw")
        {
            draw_set_color(c_white);
            draw_rectangle(_cx, _y + 44, _cx + 88, _y + 132, false);
            phonecontroller_draw_drawing(phonecontroller_get_drawing(_i, _id), _cx, _y + 44, 88, 88);
        }
    }
    if (_p.layout[$ "tilt"] != undefined)
        ui_text(_cx, _y + 88, _p.can_tilt ? "tilt " + string_format(phonecontroller_axis_x(_i, "tilt"), 1, 2) + "  " + string_format(phonecontroller_axis_y(_i, "tilt"), 1, 2) : "no tilt (HTTP)", 20, UI_DIM);
    if (_p.layout[$ "page"] != undefined)
    {
        draw_set_color(UI_ACCENT);
        draw_line_width(_cx + 50, _y + 88, _cx + 50 + lengthdir_x(40, 90 - wheel[_i]), _y + 88 + lengthdir_y(40, 90 - wheel[_i]), 8);
        ui_text(_cx + 110, _y + 88, string(wheel[_i]), 30);
    }
}
draw_set_color(c_white);
if (array_length(_all) == 0) ui_text(500, 360, "Scan the code with a phone", 36, UI_DIM, 0.5);
