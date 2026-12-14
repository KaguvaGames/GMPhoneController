// Demo: drawing helpers. 1280 x 720, one font at any size
#macro UI_W 1280
#macro UI_H 720
#macro UI_BACK #12141C
#macro UI_PANEL #1F2433
#macro UI_TEXT #F4F6FB
#macro UI_DIM #98A1B8
#macro UI_ACCENT #5C9DFF

/// Loads the demo's font in two sizes: Latin, Greek and Cyrillic letters, since players type their names
function ui_start()
{
    global.ui_font = font_add("notosans_bold.ttf", 18, false, false, 32, 1279);
    global.ui_font_big = font_add("notosans_bold.ttf", 48, false, false, 32, 1279);
    display_set_gui_size(UI_W, UI_H);
    gpu_set_texfilter(true);
    draw_set_circle_precision(32);
}

/// Text `_size` pixels high, made smaller when it is wider than `_max`. _h: 0 left, 0.5 centre, 1 right
function ui_text(_x, _y, _text, _size, _color = UI_TEXT, _h = 0, _max = 0, _alpha = 1)
{
    draw_set_font((_size > 26) ? global.ui_font_big : global.ui_font);
    draw_set_valign(fa_middle);
    draw_set_halign(fa_left);
    var _k = _size / ((_size > 26) ? 64 : 24), _w = string_width(_text) * _k;
    if (_max > 0 && _w > _max) { _k *= _max / _w; _w = _max; }
    draw_text_transformed_color(_x - _w * _h, _y, _text, _k, _k, 0, _color, _color, _color, _color, _alpha);
    draw_set_valign(fa_top);
}

function ui_box(_x, _y, _w, _h, _color, _r = 18)
{
    draw_roundrect_color_ext(_x, _y, _x + _w - 1, _y + _h - 1, _r, _r, _color, _color, false);
}

/// A player's colour dot and name
function ui_player(_x, _y, _player, _size, _max = 0)
{
    draw_set_color(phonecontroller_get_color(_player));
    draw_circle(_x + _size * 0.5, _y, _size * 0.36, false);
    draw_set_color(c_white);
    ui_text(_x + _size * 1.1, _y, phonecontroller_get_name(_player), _size, phonecontroller_is_connected(_player) ? UI_TEXT : UI_DIM, 0, _max);
}

/// The maker given to phonecontroller_set_qr: the address in, a square array of rows out (true = dark)
function phone_make_qr(_url)
{
    var _code = qrcode_create(_url), _rows = [];
    if (_code == undefined) return undefined;
    for (var _y = 0; _y < _code.size; _y++) for (var _x = 0; _x < _code.size; _x++) _rows[_y][_x] = qrcode_get_module(_code, _x, _y);
    return _rows;
}
