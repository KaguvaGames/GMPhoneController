// Three more pages of the demo: a big screen with phones in front of it. The phones are pretend phones (phonecontroller_sim_create): they join
// through the real server of this game, get the real layouts, and send their touches. Each touch is a ring of light on the glass. The games on the big screen only read
// phonecontroller_axis_x, phonecontroller_button_check and phonecontroller_get_drawing, so a real phone that joins plays too.
// A mouse or a finger on a phone in the picture uses that phone.
//
// GMPHONE_SHOW=<clip> in the environment films a clip instead: ice, one, layouts, aquarium, fish, crowd, heart (see PwReel).

/// The clip that the environment asks for, or ""
function phone_show_wanted()
{
    static _clip = environment_get_variable("GMPHONE_SHOW");
    return _clip;
}
/// Which page a clip belongs to
function phone_show_page(_clip)
{
    var _name = string_split(_clip, "-")[0];
    if (_name == "aquarium" || _name == "fish") return 1;
    return _name == "crowd" || _name == "heart" ? 2 : 0;
}
function phone_show_open(_page) { global.phone_show = _page; room_goto(rm_phone_show); }

/// A phone in the room. _sim: the pretend phone; its screen shows the layout that it got from the game
function PwPhone(_name) constructor
{
    sim = phonecontroller_sim_create({ name: _name });
    at = [0, 0, 0];
    pitch = 50;
    turn = 0;
    roll = 0;
    size = 1;
    canvas = -1;
    held = 0;               // someone uses it with the mouse: how long it still waits for more
    shaking = 0;
    seen = 0;
    sheet = [];             // what its finger has drawn: { color, width, points }
    plan = undefined;       // what it is drawing
    turn_nr = 0;
    stroke_nr = 0;
    point_nr = 0;
    rest = 0;
    stroke = 0;
    waiting = [];
    idle = 0;               // drawn by hand: how long ago
    by_hand = false;
    down = {};              // the buttons that are held
    knob = [0, 0];
    // two touches: where the light is, where it goes, and how far it has faded (0: fully there)
    fingers = [{ u: 0.5, v: 0.5, lift: 1, tu: 0.5, tv: 0.5, tl: 1 }, { u: 0.5, v: 0.5, lift: 1, tu: 0.5, tv: 0.5, tl: 1 }];
    ripples = [];
    lean = [0, 0, 0];       // how the one who holds it tilts it: to a side, to us, and the push of a tap
    /// A new touch begins where the finger lands, with a ripple
    static touch = function(_f)
    {
        _f.tl = 0;
        if (_f.lift < 0.5) return;
        _f.u = _f.tu;
        _f.v = _f.tv;
        _f.lift = 0.3;
        array_push(ripples, { u: _f.u, v: _f.v, age: 0 });
    };
    static wide = function() { return sim.layout != undefined && (sim.layout[$ "orientation"] ?? "") == "landscape"; };
    static ready = function() { return sim.state == "joined" && sim.layout != undefined; };
    static control = function(_id)
    {
        if (sim.layout == undefined) return undefined;
        var _all = sim.layout.controls;
        for (var _i = 0; _i < array_length(_all); _i++) if (_all[_i][$ "id"] == _id) return _all[_i];
        return undefined;
    };
    static color = function() { return phonecontroller_player_exists(sim.player) ? phonecontroller_get_color(sim.player) : c_gray; };
    /// The middle of a control on the screen, 0 to 1. _dx, _dy: -1 to 1 inside it
    static spot = function(_c, _dx = 0, _dy = 0)
    {
        var _bar = wide() ? 0.11 : 0.055;
        return [(_c.x + _c.w * (0.5 + _dx * 0.5)) / 100, _bar + (1 - _bar) * (_c.y + _c.h * (0.5 + _dy * 0.5)) / 100];
    };
    static stick = function(_x, _y)
    {
        var _c = control("move");
        if (_c == undefined) return;
        if (abs(_x - knob[0]) + abs(_y - knob[1]) > 0.02) { knob = [_x, _y]; sim.stick("move", _x, _y); }
        var _p = spot(_c), _f = fingers[0];
        _f.tu = _p[0] + _x * 0.10;
        _f.tv = _p[1] + _y * 0.20;
        if (abs(_x) + abs(_y) > 0.02) touch(_f); else _f.tl = 1;
    };
    static press = function(_id)
    {
        var _c = control(_id);
        if (_c == undefined || struct_exists(down, _id)) return;
        down[$ _id] = 0.16;
        sim.press(_id);
        var _p = spot(_c), _f = fingers[wide() ? 1 : 0];
        _f.tu = _p[0];
        _f.tv = _p[1];
        _f.lift = 1;
        touch(_f);
        lean[2] = 1;
    };
    /// A finger on the paper. _u, _v: 0 to 1. Three points go to the game in one message, as from the real page
    static line = function(_u, _v, _color, _width, _first)
    {
        var _c = control("draw");
        if (_c == undefined) return;
        if (_first) { flush(); stroke++; array_push(sheet, { color: _color, width: _width, points: [] }); }
        var _l = sheet[array_length(sheet) - 1];
        array_push(_l.points, _u, _v);
        array_push(waiting, round(_u * 2000), round(_v * 2000));
        if (array_length(waiting) >= 6) flush();
        var _f = fingers[0], _a = paper(_c);
        _f.tu = _a[0] + _a[2] * _u;
        _f.tv = _a[1] + _a[3] * _v;
        if (_first) _f.lift = 1;
        touch(_f);
        if (!_first) { _f.u = lerp(_f.u, _f.tu, 0.6); _f.v = lerp(_f.v, _f.tv, 0.6); }
    };
    static flush = function()
    {
        if (array_length(waiting) == 0) return;
        var _l = sheet[array_length(sheet) - 1], _hex = "#";
        static _digits = "0123456789abcdef";
        var _all = [color_get_red(_l.color), color_get_green(_l.color), color_get_blue(_l.color)];
        for (var _i = 0; _i < 3; _i++) _hex += string_char_at(_digits, (_all[_i] div 16) + 1) + string_char_at(_digits, (_all[_i] mod 16) + 1);
        sim.raw(json_stringify({ t: "draw", r: sim.revision, id: "draw", o: "line", k: stroke, c: _hex, w: _l.width, p: waiting }));
        waiting = [];
    };
    /// Where the square paper is on the screen: left, top, width, height, 0 to 1
    static paper = function(_c)
    {
        var _w = _c.w / 100, _h = _w * (wide() ? 2 : 0.5), _bar = wide() ? 0.11 : 0.055, _most = (1 - _bar) * _c.h / 100 * 0.80;
        if (_h > _most) { _w *= _most / _h; _h = _most; }
        return [(_c.x + _c.w / 2) / 100 - _w / 2, _bar + (1 - _bar) * _c.y / 100, _w, _h];
    };
    /// Where the next touch will be
    static hover = function(_id, _finger)
    {
        var _c = control(_id);
        if (_c == undefined) return;
        var _p = spot(_c);
        fingers[_finger].tu = _p[0];
        fingers[_finger].tv = _p[1];
    };
    static step = function(_dt)
    {
        held = max(0, held - _dt);
        idle += _dt;
        var _ids = struct_get_names(down);
        for (var _i = 0; _i < array_length(_ids); _i++)
        {
            down[$ _ids[_i]] -= _dt;
            if (down[$ _ids[_i]] > 0) continue;
            sim.release(_ids[_i]);
            struct_remove(down, _ids[_i]);
            fingers[wide() ? 1 : 0].tl = 1;
        }
        for (var _i = 0; _i < 2; _i++)
        {
            var _f = fingers[_i], _k = 1 - exp(-26 * _dt);
            _f.u = lerp(_f.u, _f.tu, _k);
            _f.v = lerp(_f.v, _f.tv, _k);
            _f.lift = lerp(_f.lift, _f.tl, _k);
        }
        for (var _i = array_length(ripples) - 1; _i >= 0; _i--) { ripples[_i].age += _dt; if (ripples[_i].age > 0.6) array_delete(ripples, _i, 1); }
        // the hands follow
        var _soft = 1 - exp(-7 * _dt), _paper = control("draw") != undefined, _f = fingers[0];
        lean[0] = lerp(lean[0], _paper ? (_f.lift < 0.5 ? (_f.u - 0.5) * 2 : 0) : knob[0], _soft);
        lean[1] = lerp(lean[1], _paper ? (_f.lift < 0.5 ? (_f.v - 0.4) * 2 : 0) : knob[1], _soft);
        lean[2] *= exp(-9 * _dt);
        if (array_length(sim.vibrations) > seen) { seen = array_length(sim.vibrations); shaking = 1; }
        shaking *= exp(-7 * _dt);
    };
    /// A place on its screen in the room. _lift: how far above the glass
    static world = function(_u, _v, _lift)
    {
        var _x, _y, _z = 0.06 + _lift;
        if (wide()) { _y = (_u - 0.5) * 1.66; _x = (_v - 0.5) * 0.80; }
        else { _x = (_u - 0.5) * 0.80; _y = (0.5 - _v) * 1.66; }
        _x *= size; _y *= size; _z *= size;
        var _c = dcos(roll), _s = dsin(roll), _a = _c * _x - _s * _y, _b = _s * _x + _c * _y;
        _c = dcos(pitch); _s = dsin(pitch);
        _y = _c * _b + _s * _z;
        _z = _c * _z - _s * _b;
        _c = dcos(turn); _s = dsin(turn);
        return [_c * _a + _s * _z + at[0], _y + at[1], _c * _z - _s * _a + at[2]];
    };
    /// Draws what the phone shows, from the layout it got
    static screen = function(_long)
    {
        var _w = wide() ? _long : _long div 2, _h = wide() ? _long div 2 : _long;
        if (surface_exists(canvas) && surface_get_width(canvas) != _w) surface_free(canvas);
        if (!surface_exists(canvas)) canvas = surface_create(_w, _h);
        surface_set_target(canvas);
        draw_clear(#12141c);
        if (ready())
        {
            var _bar = _h * (wide() ? 0.11 : 0.055), _all = sim.layout.controls, _own = color(), _r = min(_w, _h) * 0.06;
            draw_set_color(_own);
            draw_circle(_bar * 0.8, _bar * 0.55, _bar * 0.24, false);
            draw_set_color(c_white);
            for (var _i = 0; _i < array_length(_all); _i++)
            {
                var _c = _all[_i], _x = _c.x / 100 * _w, _y = _bar + _c.y / 100 * (_h - _bar), _cw = _c.w / 100 * _w, _ch = _c.h / 100 * (_h - _bar), _mx = _x + _cw / 2, _my = _y + _ch / 2;
                var _hex = _c[$ "color"], _col = is_string(_hex) ? (_hex == "player" ? _own : __phonecontroller_color(_hex)) : (is_numeric(_hex) ? _hex : #2a3044), _on = struct_exists(down, _c[$ "id"] ?? "");
                if (_c.type == "button")
                {
                    var _round = (_c[$ "shape"] ?? "") == "round", _q = min(_cw, _ch) / 2, _dy = _on ? _h * 0.013 : 0;
                    if (!_on) { if (_round) draw_circle_color(_mx, _my + _h * 0.014, _q, merge_color(_col, c_black, 0.55), merge_color(_col, c_black, 0.55), false); else ui_box(_x, _y + _h * 0.010, _cw, _ch, merge_color(_col, c_black, 0.55), _r); }
                    _col = merge_color(_col, c_white, _on ? 0.25 : 0);
                    if (_on) _q *= 0.95;
                    if (_round) draw_circle_color(_mx, _my + _dy, _q, merge_color(_col, c_white, 0.16), _col, false);
                    else ui_box(_x, _y + _dy, _cw, _ch, _col, _r);
                    if ((_c[$ "text"] ?? "") != "") ui_text(_mx, _my + _dy, _c.text, _round ? _q * 0.75 : _ch * 0.42, c_white, 0.5, _cw * 0.86);
                }
                else if (_c.type == "label") ui_text(_mx, _my, _c[$ "text"] ?? "", min(_ch * 0.5, _w * 0.085), #f4f6fb, 0.5, _cw);
                else if (_c.type == "stick")
                {
                    var _q = min(_cw, _ch) * 0.40;
                    draw_set_color(#2c3350);
                    draw_circle(_mx, _my, _q, false);
                    draw_set_color(#8a96c8);
                    draw_circle(_mx, _my, _q, true);
                    for (var _k = 1; _k < _h / 160; _k++) draw_circle(_mx, _my, _q - _k * 0.7, true);
                    draw_circle_color(_mx + knob[0] * _w * 0.10, _my + knob[1] * _h * 0.20, _q * 0.46, merge_color(_own, c_white, 0.35), _own, false);
                }
                else if (_c.type == "dpad")
                {
                    var _q = min(_cw, _ch) * 0.17;
                    ui_box(_mx - _q, _my - _q * 2.7, _q * 2, _q * 5.4, #3a4260, _q * 0.5);
                    ui_box(_mx - _q * 2.7, _my - _q, _q * 5.4, _q * 2, #3a4260, _q * 0.5);
                    if (_on) ui_box(_mx + _q * 0.8, _my - _q, _q * 1.9, _q * 2, _own, _q * 0.5);
                }
                else if (_c.type == "draw")
                {
                    var _a = paper(_c), _inks = [ #1B1E28, #D63B3B, #2B6FD6, #2FA84F, #E8A21C], _top = (_a[1] + _a[3]) * _h;
                    ui_box(_a[0] * _w, _a[1] * _h, _a[2] * _w, _a[3] * _h, #fbf8f0, _r * 0.6);
                    phonecontroller_draw_drawing({ strokes: sheet, aspect: 1 }, _a[0] * _w, _a[1] * _h, _a[2] * _w, _a[3] * _h);
                    for (var _k = 0; _k < 5; _k++)
                    {
                        var _px = (_a[0] + _a[2] * (0.1 + _k * 0.2)) * _w, _py = min(_top + _a[2] * _w * 0.14, (_top + _h) / 2);
                        draw_circle_color(_px, _py, _a[2] * _w * 0.085, #f4f6fb, #f4f6fb, false);
                        draw_circle_color(_px, _py, _a[2] * _w * 0.070, _inks[_k], _inks[_k], false);
                    }
                }
                else if (_c.type == "hand")
                {
                    var _n = array_length(_c.cards), _cd = _ch * 0.78, _cwd = _cd * 0.66;
                    for (var _k = 0; _k < _n; _k++)
                    {
                        var _card = _c.cards[_k], _up = _k == card ? _ch * 0.10 : 0, _kx = _mx + (_k - (_n - 1) / 2) * _cwd * 1.06 - _cwd / 2, _t = _card[$ "color"], _tc = is_string(_t) ? __phonecontroller_color(_t) : (is_numeric(_t) ? _t : c_white);
                        ui_box(_kx, _y + _ch * 0.16 - _up, _cwd, _cd, _tc, _r);
                        ui_text(_kx + _cwd / 2, _y + _ch * 0.16 - _up + _cd * 0.46, _card.text, _cd * 0.44, #1b1e28, 0.5);
                    }
                }
            }
        }
        // ---- the touches: a soft ring of light in the player's colour, and a ripple where each one began
        gpu_set_colorwriteenable(true, true, true, false);
        var _big = control("buzz") != undefined, _light = merge_color(color(), c_white, _big ? 0.75 : 0.30), _q = min(_w, _h) * (control("draw") != undefined ? 0.085 : (_big ? 0.27 : 0.19));
        for (var _i = 0; _i < array_length(ripples); _i++)
        {
            var _o = ripples[_i], _t = _o.age / 0.6, _far = _q * (1 + 1.9 * sqrt(_t));
            pw_ring(_o.u * _w, _o.v * _h, _far * 0.82, _far, _far * 1.12, _light, 0.9 * sqr(1 - _t));
        }
        for (var _i = 0; _i < 2; _i++)
        {
            var _o = fingers[_i], _a = clamp(1.3 - _o.lift * 2, 0, 1);
            if (_a <= 0) continue;
            pw_ring(_o.u * _w, _o.v * _h, _q * 0.35, _q, _q * 1.75, _light, 0.75 * _a);
            pw_ring(_o.u * _w, _o.v * _h, _q * 0.84, _q * 0.97, _q * 1.10, merge_color(_light, c_white, 0.75), _a);
        }
        gpu_set_colorwriteenable(true, true, true, true);
        surface_reset_target();
        return canvas;
    };
    card = -1;
    static free = function() { if (surface_exists(canvas)) surface_free(canvas); sim.leave(); };
}

/// The page. _scene: 0 ice, 1 aquarium, 2 sixty-four phones
function PhoneShow(_scene, _reel) constructor
{
    scene_nr = _scene;
    reel = _reel;
    name = _reel != undefined ? _reel.name : "";
    clock = 0;
    kept = 0;
    phones = [];
    bits = [];
    view = new PwView(_reel);
    view.page = self;
    st = view.stage;
    tv = undefined;
    lamp_dir = st.unit([0.42, 0.72, 0.55]);
    joined = function(_i) {};
    drew = function(_i, _control, _drawing) { if (game != undefined) game.drew(_i, _drawing); };
    game = undefined;

    // ---- the room
    ball = pw_ball();
    cube = new PwCubes(1, 1, 1).put(0, 0, 0, 1, 1, 1, #ffffff, CUBE_TINT).build();
    var _c = new PwCubes(20, 40, 2);
    _c.put(0, 0, 0, 20, 40, 1, #ffffff, CUBE_TINT).put(0, 0, 1, 20, 40, 1, #20232e);
    for (var _i = 0; _i < 4; _i++)
    {
        var _x = _i & 1 ? 19 : 0, _y = _i & 2 ? 39 : 0, _dx = _i & 1 ? -1 : 1, _dy = _i & 2 ? -1 : 1;
        _c.put(_x, _y, 0, 1, 1, 2, -1).put(_x + _dx, _y, 0, 1, 1, 2, -1).put(_x, _y + _dy, 0, 1, 1, 2, -1);
    }
    body = _c.build();
    static quad = function(_w, _h, _z, _turned)
    {
        var _uv = _turned ? [[0, 0], [0, 1], [1, 0], [1, 1]] : [[0, 1], [1, 1], [0, 0], [1, 0]];
        return pw_flat([[-_w / 2, -_h / 2, _z], [_w / 2, -_h / 2, _z], [-_w / 2, _h / 2, _z], [_w / 2, _h / 2, _z]], _uv, [0, 0, 1]);
    };
    glass = [quad(0.80, 1.66, 0.056, false), quad(0.80, 1.66, 0.056, true)];
    tv_glass = quad(17.6, 9.9, 0.16, false);
    _c = new PwCubes(184, 104, 3);
    _c.put(0, 0, 0, 184, 104, 1, #15161f).put(0, 0, 1, 184, 2, 2, #2b2e3c).put(0, 102, 1, 184, 2, 2, #2b2e3c).put(0, 0, 1, 2, 104, 2, #2b2e3c).put(182, 0, 1, 2, 104, 2, #2b2e3c);
    tv_box = _c.build();
    floor_mesh = pw_flat([[-120, 0, -12], [120, 0, -12], [-120, 0, 30], [120, 0, 30]], [[1, 0], [1, 0], [1, 0], [1, 0]]);
    wall_mesh = pw_flat([[-120, -2, 0], [120, -2, 0], [-120, 40, 0], [120, 40, 0]], [[1, 0], [1, 0], [1, 0], [1, 0]], [0, 0, 1]);

    /// How many phones, and where they float
    static set_phones = function()
    {
        static _names = ["Mia", "Leo", "Zoe", "Ben"];
        var _n = [4, 3, 64][scene_nr];
        for (var _i = 0; _i < _n; _i++) array_push(phones, new PwPhone(_i < 4 ? _names[_i] : "P" + string(_i + 1)));
    };
    static place_phones = function(_dt)
    {
        for (var _k = 0; _k < array_length(phones); _k++)
        {
            // the sixty-four keep the order of their birds
            var _p = phones[_k], _i = scene_nr == 2 && _p.ready() ? _p.sim.player : _k, _sway = sin(clock * 1.3 + _i * 1.9), _shake = _p.shaking * 0.035 * sin(clock * 95 + _i);
            if (scene_nr == 0)
            {
                _p.roll = -90 + _sway * 2 - _p.lean[0] * 8;
                _p.pitch = 38 - _p.lean[1] * 9 + _p.lean[2] * 4;
                _p.turn = (1.5 - _i) * 7;
                _p.size = 1.26;
                _p.at = [(_i - 1.5) * 2.34 + 0.4 + _shake, 2.66 + 0.05 * _sway, 5.0 - 0.10 * sqr(_i - 1.5)];
                if (name == "one" && _i == 0)
                {
                    _p.size = 2.0;
                    _p.turn = -4;
                    _p.pitch = 30 - _p.lean[1] * 9 + _p.lean[2] * 4;
                    _p.at = [0.7 + _shake, 3.86 + 0.05 * _sway, 6.3];
                }
                else if (name == "one") _p.at[1] = -9;
                if (name == "layouts" && _i == 0)
                {
                    // the one that shows every layout
                    _p.size = 2.45;
                    _p.turn = -14 + 360 * pw_ease(spin) + 9 * sin(clock * 0.8);
                    _p.pitch = 14 + 4 * sin(clock * 1.1);
                    tilted = lerp(tilted, _p.wide() ? -90 : 0, 1 - exp(-12 * _dt));
                    _p.roll = tilted - _p.lean[0] * 5;
                    _p.size = lerp(1.70, 2.35, -tilted / 90);
                    _p.at = [0.8, 4.22, 6.3];
                }
                else if (name == "layouts") _p.at[1] = -9;
            }
            else if (scene_nr == 1)
            {
                _p.pitch = 36 - _p.lean[1] * 5;
                _p.turn = (1 - _i) * 10 + _p.lean[0] * 5;
                _p.roll = _sway * 2 - _p.lean[0] * 2;
                _p.size = 1.42;
                _p.at = [(_i - 1) * 2.7 + 0.4 + _shake, 2.72 + 0.05 * _sway, 5.0];
                if (name == "fish")
                {
                    if (_i == 1) { _p.size = 1.62; _p.at = [0.6 + _shake, 3.42 + 0.05 * _sway, 5.9]; }
                    else _p.at[0] = (_i - 1) * 3.9 + 0.4;
                }
            }
            else
            {
                // four rows of sixteen: two rows of the stand side by side
                var _cx = (_i mod 16) - 7.5, _cy = _i div 16;
                _p.pitch = 46 + _p.lean[2] * 8;
                _p.roll = _sway * 1.5;
                _p.turn = -_cx * 1.2;
                _p.size = 0.58;
                _p.at = [_cx * 0.74 + 0.2, 2.15 + _cy * 0.12 + 0.03 * _sway - 0.05 * _p.lean[2], 3.5 - _cy * 0.98];
            }
        }
    };
    spin = 1;
    tilted = -90;
    static burst = function(_list, _x, _y, _z, _color, _n, _fast, _size = 0.14)
    {
        repeat (_n)
        {
            var _a = random(360), _b = random_range(5, 85), _v = random_range(0.3, 1) * _fast;
            array_push(_list, { bx: _x, by: _y, bz: _z, vx: dcos(_a) * dcos(_b) * _v, vy: dsin(_b) * _v, vz: dsin(_a) * dcos(_b) * _v, size: random_range(0.4, 1) * _size, life: random_range(0.5, 1.1), color: choose(_color, merge_color(_color, c_white, 0.6)) });
        }
    };
    static all_ready = function()
    {
        for (var _i = 0; _i < array_length(phones); _i++) if (!phones[_i].ready()) return false;
        return array_length(phones) > 0;
    };

    // ---- the mouse on a phone
    eye = [0, 5.2, 11.9];
    look = [0, 4.4, 0];
    static pointer = function()
    {
        var _mx = (device_mouse_x_to_gui(0) / UI_W * 2 - 1) * 16 / 9 / 1.9, _my = (1 - device_mouse_y_to_gui(0) / UI_H * 2) / 1.9, _f = st.unit([look[0] - eye[0], look[1] - eye[1], look[2] - eye[2]]), _r = st.unit(st.cross(_f, [0, 1, 0])), _u = st.cross(_r, _f), _d = [];
        for (var _k = 0; _k < 3; _k++) _d[_k] = _f[_k] + _r[_k] * _mx + _u[_k] * _my;
        for (var _i = 0; _i < array_length(phones); _i++)
        {
            var _p = phones[_i], _o = _p.world(0, 0, 0), _a = _p.world(1, 0, 0), _b = _p.world(0, 1, 0), _ax = [], _bx = [], _e = [];
            for (var _k = 0; _k < 3; _k++) { _ax[_k] = _a[_k] - _o[_k]; _bx[_k] = _b[_k] - _o[_k]; _e[_k] = _o[_k] - eye[_k]; }
            var _n = st.cross(_ax, _bx), _dn = _d[0] * _n[0] + _d[1] * _n[1] + _d[2] * _n[2];
            if (abs(_dn) < 0.0001) continue;
            var _t = (_e[0] * _n[0] + _e[1] * _n[1] + _e[2] * _n[2]) / _dn, _q = [_d[0] * _t - _e[0], _d[1] * _t - _e[1], _d[2] * _t - _e[2]];
            var _u1 = (_q[0] * _ax[0] + _q[1] * _ax[1] + _q[2] * _ax[2]) / (_ax[0] * _ax[0] + _ax[1] * _ax[1] + _ax[2] * _ax[2]), _v1 = (_q[0] * _bx[0] + _q[1] * _bx[1] + _q[2] * _bx[2]) / (_bx[0] * _bx[0] + _bx[1] * _bx[1] + _bx[2] * _bx[2]);
            if (_u1 > -0.03 && _u1 < 1.03 && _v1 > -0.03 && _v1 < 1.03) return { phone: _p, u: _u1, v: _v1 };
        }
        return undefined;
    };
    using = undefined;
    static use_mouse = function()
    {
        var _hit = pointer(), _first = mouse_check_button_pressed(mb_left);
        if (_first && _hit != undefined && _hit.phone.ready()) { using = _hit.phone; if (using.control("draw") != undefined && !using.by_hand) { using.sheet = []; using.waiting = []; using.plan = undefined; using.by_hand = true; using.sim.draw_action("draw", "clear"); } }
        if (using == undefined) return;
        using.held = 3;
        using.idle = 0;
        if (!mouse_check_button(mb_left))
        {
            if (using.control("move") != undefined) using.stick(0, 0);
            using = undefined;
            return;
        }
        if (_hit == undefined || _hit.phone != using) return;
        var _m = using.control("move"), _all = using.sim.layout.controls;
        if (_m != undefined && _hit.u < 0.5)
        {
            var _p = using.spot(_m), _dx = (_hit.u - _p[0]) / 0.10, _dy = (_hit.v - _p[1]) / 0.20, _l = max(1, point_distance(0, 0, _dx, _dy));
            using.stick(_dx / _l, _dy / _l);
        }
        else for (var _i = 0; _i < array_length(_all); _i++)
        {
            var _c = _all[_i], _p = using.spot(_c);
            if (_c.type == "button" && _first && abs(_hit.u - _p[0]) < _c.w / 200 && abs(_hit.v - _p[1]) < _c.h / 200) using.press(_c.id);
            if (_c.type == "draw") { var _a = using.paper(_c); using.line(clamp((_hit.u - _a[0]) / _a[2], 0, 1), clamp((_hit.v - _a[1]) / _a[3], 0, 1), using.color(), 0.05, _first); }
        }
    };

    static step = function(_dt)
    {
        clock += _dt;
        if (reel == undefined) use_mouse();
        for (var _i = 0; _i < array_length(phones); _i++) phones[_i].step(_dt);
        place_phones(_dt);
        game.step(_dt);
    };
    static move_bits = function(_list, _dt, _floor)
    {
        for (var _i = array_length(_list) - 1; _i >= 0; _i--)
        {
            var _b = _list[_i];
            _b.vy -= 12 * _dt;
            _b.bx += _b.vx * _dt;
            _b.by += _b.vy * _dt;
            _b.bz += _b.vz * _dt;
            if (_b.by < _floor) { _b.by = _floor; _b.vy = 0; _b.vx *= 0.9; _b.vz *= 0.9; }
            _b.life -= _dt;
            if (_b.life <= 0) array_delete(_list, _i, 1);
        }
    };
    static draw_bits = function(_st, _list)
    {
        for (var _i = 0; _i < array_length(_list); _i++)
        {
            var _b = _list[_i];
            _st.tint(_b.color, 0.25);
            _st.place(_b.bx, _b.by, _b.bz, _b.size * min(1, _b.life * 3), _b.life * 300);
            _st.draw(cube);
        }
    };
    static update = function()
    {
        if (reel == undefined) { step(min(0.05, delta_time / 1000000)); return; }
        // a film begins when everybody has joined and the game is in full swing. One picture is one sixtieth of a second
        if (!all_ready()) return;
        step(1 / 60);
        if (clock > lead) kept++;
        if (kept > long * 60) reel.finish();
    };
    lead = 2;
    long = 9;
    if (name == "one") { lead = 5; long = 8; }
    if (name == "layouts") { lead = 1; long = 9; }
    if (name == "aquarium") { lead = 4.5; long = 10; }
    if (name == "fish") { lead = 6; long = 8; }
    if (name == "crowd" || name == "heart") { lead = name == "heart" ? 9 : 1; long = 8; }

    // ---- the picture of the room
    static sun = function() { return [[0, 3, 1.5], lamp_dir, 14, 50, 0.55]; };
    /// A box of the room: its middle on the ground, how large
    static box = function(_color, _x, _y, _z, _w, _h, _d, _glow = 0)
    {
        st.tint(_color, _glow);
        st.stretch(_w, _h, _d);
        st.place(_x, _y, _z, 1);
        st.draw(cube);
        st.stretch(1, 1, 1);
    };
    /// A living room in the evening: a low cabinet, a wooden table, a lamp and a plant
    static furniture = function(_shadow)
    {
        box(#8a5a3c, 0, 0.25, -2.45, 15.6, 1.02, 1.7);
        for (var _i = 0; _i < 4; _i++) box(#a06c48, (_i - 1.5) * 3.86, 0.36, -1.62, 3.7, 0.80, 0.10);
        for (var _i = 0; _i < 4; _i++) box(#e8c08a, (_i - 1.5) * 3.86, 0.98, -1.54, 0.7, 0.07, 0.07);
        // the table, of five boards
        for (var _i = 0; _i < 5; _i++) box([ #b07a4e, #a87048, #b88054, #a66e46, #b27c50][_i], 0, 1.42, -0.1 + _i * 1.62, 17.4, 0.22, 1.58);
        box(#6c432c, -7.9, 0, 0.2, 0.5, 1.42, 0.5);
        box(#6c432c, 7.9, 0, 0.2, 0.5, 1.42, 0.5);
        // the lamp
        box(#4a3428, 11.1, 0, -1.9, 1.5, 0.14, 1.2);
        box(#4a3428, 11.1, 0.1, -1.9, 0.14, 7.2, 0.14);
        box(#ffb068, 11.1, 6.9, -1.9, 2.3, 1.1, 1.7, _shadow ? 0 : 0.34);
        box(#ffb870, 11.1, 8.0, -1.9, 1.8, 0.9, 1.3, _shadow ? 0 : 0.34);
        // the plant
        box(#c8643c, -11.2, 0, -1.9, 1.7, 1.7, 1.4);
        box(#d87a4e, -11.2, 1.5, -1.9, 1.9, 0.3, 1.6);
        static _leaves = [[0, 1.6, 0, 2.5], [-0.5, 2.9, 0.1, 2.1], [0.45, 3.7, -0.1, 1.9], [-0.15, 4.8, 0, 1.5], [0.1, 5.8, 0, 1.0]];
        for (var _i = 0; _i < 5; _i++)
        {
            var _l = _leaves[_i];
            st.tint(merge_color(#3d7f48, #7fae52, _i / 5), 0);
            st.place(-11.2 + _l[0] + 0.03 * sin(clock * 0.8 + _i) * _i, _l[1], -1.9 + _l[2], _l[3]);
            st.draw(ball);
        }
    };
    static things = function(_shadow)
    {
        st.tint(c_white, 0);
        st.place(0, 1.33, -3.2, 0.0985);
        st.draw(tv_box);
        furniture(_shadow);
        for (var _i = 0; _i < array_length(phones); _i++)
        {
            var _p = phones[_i];
            if (!_p.ready() || _p.at[1] < -3) continue;
            st.tint(_p.color(), 0.03);
            st.tip(_p.pitch, _p.roll);
            // the model stands on its foot: it turns around its middle
            st.set("u_middle", 20);
            st.place(_p.at[0], _p.at[1], _p.at[2], 0.045 * _p.size, _p.turn);
            st.draw(body);
            st.set("u_middle", 0);
            st.tip(0);
        }
        draw_bits(st, bits);
    };
    static scene = function(_step)
    {
        var _t = reel != undefined ? clock - lead : clock;
        // the big screen fills two thirds of the picture, the phones are below it
        eye = [0.6 * sin(clock * 0.3), 5.4, 10.7];
        look = [0, 4.66, 0];
        var _k = pw_ease(_t / 8);
        if (name == "one") { eye = [lerp(-1.3, 0.9, _k), lerp(5.2, 5.5, _k), lerp(11.0, 10.3, _k)]; look = [0, 4.7, 0]; }
        if (name == "fish") { eye = [lerp(1.6, -0.5, _k), lerp(5.3, 5.5, _k), lerp(10.2, 10.9, _k)]; look = [lerp(0.2, 0, _k), 4.7, 0]; }
        if (name == "layouts") { eye = [0.9 * sin(clock * 0.5), 5.1, 10.7]; look = [0, 4.75, 0]; }
        if (scene_nr == 2)
        {
            eye = [1.2 * sin(clock * 0.35), 7.9, 11.3];
            look = [0, 5.1, 0];
            if (name == "crowd") { eye = [lerp(-5.0, 1.2, _k), lerp(6.2, 7.9, _k), lerp(10.4, 11.3, _k)]; look = [lerp(-0.6, 0, _k), lerp(4.7, 5.1, _k), 0]; }
            if (name == "heart") { eye = [lerp(1.6, -1.2, _k), lerp(8.3, 7.5, _k), lerp(11.8, 10.9, _k)]; look = [0, lerp(5.15, 5.4, _k), 0]; }
        }
        st.camera(eye, look, 1.9, 0.3, 120);
        // the light of the screen falls on the table and the phones, the lamp's on the wall
        var _glow = game.light, _lamps = [[-5, 4.4, 0.6, 10, _glow, 1.0], [5, 4.4, 0.6, 10, _glow, 1.0], [0, 4.4, 2.6, 9, _glow, 0.85], [11.1, 8.6, 0.6, 13, #ff9c50, 1.2], [-11.4, 9.5, 1.5, 13, #ff9a58, 0.7]];
        if (scene_nr < 2) for (var _i = 0; _i < min(3, array_length(phones)); _i++) array_push(_lamps, [phones[_i].at[0], phones[_i].at[1] - 0.5, phones[_i].at[2] + 0.2, 2.2, phones[_i].color(), 0.5]);
        st.lamps(_lamps);
        st.color4("u_back", #4a2e22, 0.0004);
        st.color4("u_low", #4a3026, 0);
        st.color4("u_high", #7c5c4a, 0);
        st.color4("u_sun_color", #ffd2a0, 0);
        st.set("u_job", 1, clock, 0, _step);
        st.tint(#d09068, 0);
        st.place(0, 0, -3.4, 1);
        st.draw(wall_mesh);
        st.tint(#8a5840, 0);
        st.place(0, 0, 0, 1);
        st.draw(floor_mesh);
        box(#f0dcc0, 0, 0, -3.36, 80, 0.5, 0.12);
        st.set("u_job", 1, clock, 0.35, _step);
        things(false);
        // ---- what the screens show
        gpu_set_tex_filter(true);
        st.set("u_job", 6, clock, 0, 0);
        st.tint(c_white, 1.0);
        st.place(0, 6.45, -3.31, 1);
        vertex_submit(tv_glass, pr_trianglelist, surface_get_texture(tv_picture));
        for (var _i = 0; _i < array_length(phones); _i++)
        {
            var _p = phones[_i];
            if (!_p.ready() || _p.at[1] < -3 || !surface_exists(_p.canvas)) continue;
            st.tip(_p.pitch, _p.roll);
            st.place(_p.at[0], _p.at[1], _p.at[2], _p.size, _p.turn);
            vertex_submit(glass[_p.wide() ? 1 : 0], pr_trianglelist, surface_get_texture(_p.canvas));
        }
        st.tip(0);
        gpu_set_tex_filter(false);
    };
    static draw = function()
    {
        gpu_set_tex_filter(true);
        if (reel != undefined && kept == 0) { draw_clear(c_black); return; }
        if (!all_ready()) { draw_clear(UI_BACK); ui_text(640, 360, phonecontroller_is_running() ? "The phones join..." : phonecontroller_last_error(), 30, UI_TEXT, 0.5, 1100); return; }
        var _long = reel == undefined ? (scene_nr == 2 ? 192 : 512) : (scene_nr == 2 ? 384 : 1280);
        for (var _i = 0; _i < array_length(phones); _i++) phones[_i].screen(_long);
        game.before_picture();
        if (tv.wide == 0) tv.wide = reel != undefined ? 2560 : pw_best_width([320, 480, 640, 960, 1280], method(tv, function(_p) { return picture(_p); }));
        tv_picture = tv.picture(tv.wide);
        view.draw();
        gpu_set_tex_filter(true);
        if (reel != undefined) return;
        ui_text(640, 700, game.hint, 20, UI_TEXT, 0.5);
        ui_box(14, 12, 168, 40, UI_PANEL, 14);
        ui_text(98, 32, "Back to menu", 20, UI_TEXT, 0.5);
        ui_text(1262, 24, phonecontroller_get_short_address() + "   " + phonecontroller_get_code(), 20, UI_DIM, 1);
    };
    tv_picture = -1;
    static clean = function()
    {
        gpu_set_tex_filter(true);
        for (var _i = 0; _i < array_length(phones); _i++) phones[_i].free();
        game.clean();
        view.free();
        tv.free();
        var _all = [ball, cube, body, glass[0], glass[1], tv_glass, tv_box, floor_mesh, wall_mesh];
        for (var _i = 0; _i < array_length(_all); _i++) vertex_delete_buffer(_all[_i]);
        phonecontroller_stop();
    };

    phonecontroller_start({ game_name: "Phone show", max_players: scene_nr == 2 ? 64 : 8, timeout: 30, on_join: joined, on_drawing: drew,
        layout: [dash_layout(), phonecontroller_layout_drawing("Draw a fish"), phonecontroller_layout_buzzer("HOP")][scene_nr],
        colors: scene_nr == 2 ? rainbow() : [ #ff5a6e, #3fa8ff, #ffc23a, #58d878, #c07aff, #ff9a4a, #50e0d8, #f080c8] });
    static dash_layout = function()
    {
        var _l = phonecontroller_layout_gamepad(["SLIDE"]);
        _l.controls[1].color = "player";
        return _l;
    };
    static rainbow = function() { var _a = []; for (var _i = 0; _i < 64; _i++) _a[_i] = make_color_hsv(((_i mod 8) * 22 + (_i div 8) * 9) mod 256, 190, 245); return _a; };
    game = scene_nr == 0 ? new PwIce(self) : (scene_nr == 1 ? new PwAquarium(self) : new PwStand(self));
    tv = new PwView(_reel);
    tv.page = game;
    game.st = tv.stage;
    set_phones();
}

/// Four penguins on a piece of ice. Stick: move. Button: slide on the belly
function PwIce(_show) constructor
{
    show = _show;
    st = undefined;
    clock = 0;
    light = #7ab8e8;
    hint = "Use a phone with the mouse: the stick moves, the button slides. Push the others into the water. Real phones can join";
    bits = [];
    who = {};
    dir = show.st.unit([-0.45, 0.70, 0.55]);
    static drew = function(_i, _d) {};
    birds = [];
    for (var _i = 0; _i < 3; _i++)
    {
        // it looks towards +x
        var _c = new PwCubes(14, 20, 14), _k = #2a3350, _w = #f6f4f0, _o = #ff9a2e, _b = _i == 2 ? 0 : (_i == 0 ? 1 : -1);
        _c.put(3, 1, 3, 8, 12, 8, _k).put(4, 1, 2, 6, 11, 10, _k).put(2, 2, 4, 10, 10, 6, _k).put(10, 2, 4, 2, 9, 6, _w).put(4, 12, 3, 7, 5, 8, _k).put(3, 13, 4, 9, 4, 6, _k);
        _c.put(11, 13, 4, 1, 3, 2, _w).put(11, 13, 8, 1, 3, 2, _w).put(12, 13, 4, 1, 2, 1, #14141c).put(12, 13, 9, 1, 2, 1, #14141c).put(11, 11, 5, 3, 2, 4, _o);
        _c.put(3, 10, 2, 9, 2, 10, #ffffff, CUBE_TINT).put(10, 6, 9, 2, 5, 2, #ffffff, CUBE_TINT).put(3, 17, 3, 8, 1, 8, #ffffff, CUBE_TINT).put(4, 18, 4, 6, 1, 6, #e8e8e8, CUBE_TINT).put(6, 19, 6, 2, 1, 2, #ffffff);
        _c.put(6 + _b * 2, 0, 3, 5, 1, 3, _o).put(6 - _b * 2, 0, 8, 5, 1, 3, _o);
        if (_i == 2) _c.put(4, 8, 0, 4, 2, 2, _k).put(4, 8, 12, 4, 2, 2, _k);
        else _c.put(4, 4, 1, 4, 7, 1, _k).put(4, 4, 12, 4, 7, 1, _k);
        array_push(birds, _c.build());
    }
    static disc = function(_n, _deep, _seed)
    {
        var _c = new PwCubes(_n, _deep, _n), _m = (_n - 1) / 2;
        for (var _x = 0; _x < _n; _x++) for (var _z = 0; _z < _n; _z++)
        {
            var _a = point_direction(0, 0, _x - _m, _z - _m), _r = point_distance(0, 0, _x - _m, _z - _m) / (_m + 0.3), _edge = 0.95 + 0.05 * dsin(_a * 3 + _seed * 50) + 0.03 * dsin(_a * 7 + _seed * 90), _q = frac(abs(sin(_x * 127.1 + _z * 311.7 + _seed) * 43758.5));
            if (_r > _edge) continue;
            for (var _y = 0; _y < _deep; _y++) _c.put(_x, _y, _z, 1, 1, 1, _y == _deep - 1 ? merge_color(#eef8ff, #b8dcf4, _q * 0.55 + (_r > _edge - 0.07 ? 0.3 : 0)) : merge_color(#58b8e8, #2f78c0, 1 - _y / _deep));
        }
        return _c.build();
    };
    ice = disc(56, 4, 1);
    floe = disc(16, 3, 2);
    var _c = new PwCubes(22, 26, 18);
    for (var _x = 0; _x < 22; _x++) for (var _z = 0; _z < 18; _z++)
    {
        var _h = 24 * (1 - point_distance(0, 0, (_x - 10) / 11, (_z - 8) / 9)) + 4 * sin(_x * 0.9) + 3 * sin(_z * 1.1 + _x * 0.3);
        for (var _y = 0; _y < min(26, _h); _y++) _c.put(_x, _y, _z, 1, 1, 1, merge_color(#d8f0ff, #5a9ce0, 1 - _y / max(6, _h)));
    }
    berg = _c.build();
    _c = new PwCubes(18, 12, 18);
    for (var _x = 0; _x < 18; _x++) for (var _y = 0; _y < 12; _y++) for (var _z = 0; _z < 18; _z++)
    {
        var _r = sqrt(sqr(_x - 8.5) + sqr(_y * 0.95) + sqr(_z - 8.5));
        if (_r < 9 && _r > 7.2) _c.put(_x, _y, _z, 1, 1, 1, (_y mod 3 == 0 || (_x + _z + (_y div 3) * 2) mod 5 == 0) ? #b0cfe8 : #f0f8ff);
    }
    _c.put(6, 0, 15, 6, 6, 3, #f0f8ff).put(7, 0, 14, 4, 5, 4, -1).put(7, 0, 12, 4, 5, 1, #ffb050, CUBE_GLOW);
    hut = _c.build();
    _c = new PwCubes(5, 16, 5);
    _c.put(2, 0, 2, 1, 12, 1, #6a4a3a).put(1, 12, 1, 3, 3, 3, #ffffff, CUBE_TINT + CUBE_GLOW).put(1, 15, 1, 3, 1, 3, #3a2a2a);
    lantern = _c.build();
    sea = pw_flat([[-150, 0, -150], [150, 0, -150], [-150, 0, 40], [150, 0, 40]], [[1, 0], [1, 0], [1, 0], [1, 0]]);
    sky_mesh = pw_flat([[-300, 180, 0], [300, 180, 0], [-300, -30, 0], [300, -30, 0]], [[1, 0], [1, 0], [1, 0], [1, 0]], [0, 0, 1]);

    static get = function(_i)
    {
        var _key = string(_i);
        if (!struct_exists(who, _key)) { var _a = _i * 90 + 45; who[$ _key] = { nr: _i, x: dcos(_a) * 3, z: dsin(_a) * 3, y: 0, vx: 0, vz: 0, vy: 0, face: _a + 180, slide: 0, wet: 0, wait: 0, flat: 1, plan: random(1), sx: 0, sy: 0 }; }
        return who[$ _key];
    };
    static step = function(_dt)
    {
        clock += _dt;
        show.move_bits(bits, _dt, -0.55);
        var _all = phonecontroller_get_players(), _n = array_length(_all), _now = [];
        for (var _k = 0; _k < _n; _k++)
        {
            var _i = _all[_k], _b = get(_i);
            if (_i == star()) continue;
            array_push(_now, _b);
            _b.flat = lerp(1, _b.flat, exp(-8 * _dt));
            if (_b.wet > 0)
            {
                // it jumps out of the water again
                _b.wet -= _dt;
                if (_b.wet <= 0) { _b.vy = 9; _b.vx = -_b.x * 1.1; _b.vz = -_b.z * 1.1; _b.y = -0.8; _b.fly = true; show.burst(bits, _b.x, -0.5, _b.z, #9ae0ff, 24, 6); }
                continue;
            }
            if (_b.y != 0 || _b.vy != 0)
            {
                _b.vy -= 20 * _dt;
                _b.y += _b.vy * _dt;
                _b.x += _b.vx * _dt;
                _b.z += _b.vz * _dt;
                var _on = point_distance(0, 0, _b.x, _b.z) < 5.35;
                if (_on && _b.y <= 0 && _b.vy < 0 && _b.y > -0.5) { _b.y = 0; _b.vy = 0; _b.vx *= 0.3; _b.vz *= 0.3; _b.flat = 0.7; }
                else if (_b.y < -1.2) { _b.wet = 0.9; show.burst(bits, _b.x, -0.5, _b.z, #9ae0ff, 34, 7); phonecontroller_vibrate(_i, [120, 60, 120]); }
                continue;
            }
            // ---- this is all the game asks the phone
            var _sx = phonecontroller_axis_x(_i, "move"), _sy = phonecontroller_axis_y(_i, "move");
            _b.slide = max(0, _b.slide - _dt);
            if (phonecontroller_button_check_pressed(_i, "a") && _b.slide <= 0)
            {
                var _l = point_distance(0, 0, _sx, _sy), _dx = _l > 0.1 ? _sx / _l : dcos(_b.face), _dz = _l > 0.1 ? _sy / _l : dsin(_b.face);
                _b.vx += _dx * 9;
                _b.vz += _dz * 9;
                _b.slide = 0.75;
                show.burst(bits, _b.x, 0.1, _b.z, #f0f8ff, 10, 4);
            }
            var _slow = exp(-(_b.slide > 0 ? 1.3 : 3.2) * _dt), _push = _b.slide > 0 ? 6 : 17;
            _b.vx = (_b.vx + _sx * _push * _dt) * _slow;
            _b.vz = (_b.vz + _sy * _push * _dt) * _slow;
            _b.x += _b.vx * _dt;
            _b.z += _b.vz * _dt;
            if (point_distance(0, 0, _b.vx, _b.vz) > 0.4) { var _w = darctan2(_b.vz, _b.vx), _df = ((_w - _b.face + 540) mod 360) - 180; _b.face += _df * (1 - exp(-11 * _dt)); }
            if (_b.slide > 0.1 && random(1) < 0.6) show.burst(bits, _b.x, 0.05, _b.z, #f0f8ff, 1, 2);
            if (point_distance(0, 0, _b.x, _b.z) > 5.45) { _b.vy = 2.5; _b.y = 0.01; _b.vx *= 1.2; _b.vz *= 1.2; }
        }
        for (var _a = 0; _a < array_length(_now); _a++) for (var _c = _a + 1; _c < array_length(_now); _c++)
        {
            var _p = _now[_a], _q = _now[_c], _d = point_distance(_p.x, _p.z, _q.x, _q.z);
            if (_d > 1.75 || _d == 0 || _p.y < -0.2 || _q.y < -0.2 || _p.y > 0.8 || _q.y > 0.8 || _p.wet > 0 || _q.wet > 0) continue;
            var _nx = (_q.x - _p.x) / _d, _nz = (_q.z - _p.z) / _d, _v = (_p.vx - _q.vx) * _nx + (_p.vz - _q.vz) * _nz, _fix = (1.75 - _d) / 2;
            _p.x -= _nx * _fix; _p.z -= _nz * _fix; _q.x += _nx * _fix; _q.z += _nz * _fix;
            if (_v <= 0) continue;
            _v = _v * 1.0 + 1.2;
            var _pa = _p.slide > _q.slide ? 0.55 : 1.25, _pb = _q.slide > _p.slide ? 0.55 : 1.25;
            _p.vx -= _nx * _v * _pa; _p.vz -= _nz * _v * _pa; _q.vx += _nx * _v * _pb; _q.vz += _nz * _v * _pb;
            if (_v < 4) continue;
            _p.flat = 0.75; _q.flat = 0.75;
            show.burst(bits, (_p.x + _q.x) / 2, 0.7, (_p.z + _q.z) / 2, #fff0b0, 12, 5);
            phonecontroller_vibrate(_p.nr, 40);
            phonecontroller_vibrate(_q.nr, 40);
        }
        think(_dt, _now);
    };
    /// What the fingers of the pretend phones do
    static think = function(_dt, _now)
    {
        for (var _k = 0; _k < array_length(show.phones); _k++)
        {
            var _p = show.phones[_k];
            if (!_p.ready() || _p.held > 0 || !phonecontroller_player_exists(_p.sim.player)) continue;
            if (show.name == "layouts" && _k == 0) { tour(_p, _dt); continue; }
            var _b = get(_p.sim.player), _best = undefined, _bd = 99, _far = point_distance(0, 0, _b.x, _b.z);
            for (var _i = 0; _i < array_length(_now); _i++) if (_now[_i] != _b && _now[_i].wet <= 0) { var _d = point_distance(_b.x, _b.z, _now[_i].x, _now[_i].z); if (_d < _bd) { _bd = _d; _best = _now[_i]; } }
            var _gx = 0, _gz = 0;
            if (_far > 3.9) { _gx = -_b.x / _far; _gz = -_b.z / _far; }
            else if (_best != undefined)
            {
                var _tx = _best.x + _best.vx * 0.15 - _b.x, _tz = _best.z + _best.vz * 0.15 - _b.z, _l = max(0.1, point_distance(0, 0, _tx, _tz)), _w = sin(clock * 2.1 + _k * 2) * 0.35;
                _gx = _tx / _l - _tz / _l * _w;
                _gz = _tz / _l + _tx / _l * _w;
            }
            _b.sx = lerp(_b.sx, _gx, 1 - exp(-9 * _dt));
            _b.sy = lerp(_b.sy, _gz, 1 - exp(-9 * _dt));
            var _len = max(1, point_distance(0, 0, _b.sx, _b.sy));
            _p.stick(_b.sx / _len, _b.sy / _len);
            _p.hover("a", 1);
            _b.plan -= _dt;
            if (_b.plan <= 0 && _best != undefined && _bd < 3.6 && _far < 3.9 && _b.y == 0 && _b.wet <= 0) { _p.press("a"); _b.plan = random_range(0.9, 1.7); }
        }
    };
    /// The one whose phone shows every layout doesn't play
    static star = function() { return show.name == "layouts" && array_length(show.phones) > 0 ? show.phones[0].sim.player : -1; };
    tour_nr = 0;
    tour_next = undefined;
    tour_wait = 0.9;
    /// One phone gets one layout after another
    static tour = function(_p, _dt)
    {
        show.spin = min(1, show.spin + _dt * 2.2);
        tour_wait -= _dt;
        if (tour_wait <= 0)
        {
            tour_nr++;
            tour_wait = 1.5;
            show.spin = 0;
            _p.card = -1;
            _p.sheet = [];
            var _cards = [];
            for (var _i = 0; _i < 5; _i++) array_push(_cards, { id: string(_i), text: string(_i + 1), color: [ #8FD3FF, #A9E5A0, #FFE08A, #FFB27A, #FF9AA8][_i] });
            var _all = [phonecontroller_layout_gamepad(["1", "2"]), phonecontroller_layout_gamepad(["1", "2", "3", "4"], true), phonecontroller_layout_buzzer("HOP"), phonecontroller_layout_choices("?", ["1", "2", "3", "4"]), phonecontroller_layout_hand(_cards), phonecontroller_layout_drawing("")];
            // our own colours for the round buttons: a layout is a plain struct
            for (var _i = 0; _i < 2; _i++) for (var _j = 1; _j < array_length(_all[_i].controls); _j++) _all[_i].controls[_j].color = [ #FF5FA2, #2EC4B6, #9B6BFF, #FF8A3D][_j - 1];
            tour_next = _all[tour_nr mod 6];
        }
        // it changes while we see the back of the phone
        if (tour_next != undefined && show.spin > 0.4) { phonecontroller_set_layout(_p.sim.player, tour_next); tour_next = undefined; }
        if (show.spin < 1) { _p.fingers[0].tl = 1; _p.fingers[1].tl = 1; return; }
        var _t = 1.5 - tour_wait, _n = tour_nr mod 6;
        if (_n == 0) { _p.stick(dcos(_t * 420), dsin(_t * 420)); if (frac(_t * 3) < 0.3) _p.press(floor(_t * 3) & 1 ? "a" : "b"); }
        if (_n == 1) { _p.hover("dpad", 0); _p.fingers[0].tu += 0.08; _p.fingers[0].tl = 0; if (frac(_t * 4) < 0.3) _p.press(["a", "b", "x", "y"][floor(_t * 4) mod 4]); }
        if (_n == 2 && frac(_t * 3) < 0.3) _p.press("buzz");
        if (_n == 3 && frac(_t * 3.4) < 0.3) _p.press("choice" + string([2, 0, 3, 1][floor(_t * 3.4) mod 4]));
        if (_n == 4) { _p.card = clamp(floor((_t - 0.45) * 5), 0, 4); _p.fingers[0].tu = 0.5 + (_p.card - 2) * 0.17; _p.fingers[0].tv = 0.62; _p.fingers[0].tl = 0.1; }
        if (_n == 5) { var _a = (_t - 0.45) * 400; _p.line(0.5 + 0.34 * dcos(_a) * (0.7 + 0.3 * dcos(_a * 5)), 0.5 + 0.34 * dsin(_a) * (0.7 + 0.3 * dcos(_a * 5)), #2B6FD6, 0.04, array_length(_p.sheet) == 0); }
    };
    static before_picture = function() {};
    static sun = function() { return [[0, 0, -1], dir, 11, 40, 0.34]; };
    static things = function(_shadow)
    {
        st.tint(c_white, 0);
        st.place(0, -0.76, 0, 0.19);
        st.draw(ice);
        st.place(-8.5, -0.55 + 0.08 * sin(clock), -5, 0.20, 20 + 3 * sin(clock * 0.4));
        st.draw(floe);
        st.place(8.6, -0.55 + 0.08 * sin(clock + 2), -3.5, 0.24, 50);
        st.draw(floe);
        st.place(7.8, -0.55 + 0.08 * sin(clock + 1), 4.6, 0.15, 10);
        st.draw(floe);
        st.place(-8.4, 0.05 + 0.08 * sin(clock), -5.2, 0.15, 30);
        st.draw(hut);
        static _posts = [[45, #ff6a7a], [135, #ffd050], [225, #6ad0ff], [315, #7af09a]];
        for (var _i = 0; _i < 4; _i++)
        {
            st.tint(_posts[_i][1], 0.2);
            st.place(dcos(_posts[_i][0]) * 4.95, 0, dsin(_posts[_i][0]) * 4.95, 0.095);
            st.draw(lantern);
        }
        var _all = struct_get_names(who);
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            var _b = who[$ _all[_k]];
            if (_b.wet > 0 || !phonecontroller_player_exists(_b.nr) || _b.nr == star()) continue;
            var _v = point_distance(0, 0, _b.vx, _b.vz), _lie = pw_ease(min(_b.slide * 4, (0.75 - _b.slide) * 9)) * (_b.slide > 0 ? 1 : 0), _walk = _v > 0.5 && _lie < 0.5;
            st.tint(phonecontroller_get_color(_b.nr), 0.03);
            st.tip(_walk ? 9 * sin(clock * 17 + _b.nr) : 0, -78 * _lie - min(12, _v * 2) * (1 - _lie));
            st.place(_b.x - dcos(_b.face) * 0.7 * _lie, _b.y + 0.52 * _lie, _b.z - dsin(_b.face) * 0.7 * _lie, 0.108, -_b.face, _b.flat);
            st.draw(birds[_lie > 0.5 || _b.y != 0 ? 2 : (_walk ? floor(clock * 9 + _b.nr) & 1 : 0)]);
            st.tip(0);
        }
        show.draw_bits(st, bits);
    };
    static scene = function(_step)
    {
        st.camera([1.6 * sin(clock * 0.33), 4.9 + 0.4 * sin(clock * 0.27), 10.2], [0, 2.0, -0.7], 1.9, 0.3, 400);
        var _lamps = [[-8.2, 1.0, -3.6, 5, #ffb050, 1.4]];
        static _posts = [[45, #ff6a7a], [135, #ffd050], [225, #6ad0ff], [315, #7af09a]];
        for (var _i = 0; _i < 4; _i++) array_push(_lamps, [dcos(_posts[_i][0]) * 4.7, 1.5, dsin(_posts[_i][0]) * 4.7, 4.5, _posts[_i][1], 1.3]);
        st.lamps(_lamps);
        st.set("u_north", 0.85);
        st.color4("u_back", #1c3a68, 0.0006);
        st.color4("u_low", #16244a, 0);
        st.color4("u_high", #3a6a9c, 0);
        st.color4("u_sun_color", #cfe4ff, 0);
        gpu_set_zwriteenable(false);
        st.set("u_job", 7, clock, 0, 0);
        st.place(0, 0, -140, 1);
        st.draw(sky_mesh);
        gpu_set_zwriteenable(true);
        st.set("u_job", 4, clock, 0, 0);
        st.tint(#0c3a5c, 0);
        st.place(0, -0.6, 0, 1);
        st.draw(sea);
        st.set("u_job", 1, clock, 0.12, _step);
        st.tint(c_white, 0);
        st.place(-17, -0.8, -24, 0.42, 30);
        st.draw(berg);
        st.place(14, -0.8, -30, 0.55, 200);
        st.draw(berg);
        st.place(33, -0.8, -38, 0.6, 90);
        st.draw(berg);
        things(false);
        st.set("u_north", 0);
    };
    static clean = function() { var _all = [birds[0], birds[1], birds[2], ice, floe, berg, hut, lantern, sea, sky_mesh]; for (var _i = 0; _i < array_length(_all); _i++) vertex_delete_buffer(_all[_i]); };
}

/// Fish that the players draw swim in the big screen
function PwAquarium(_show) constructor
{
    show = _show;
    st = undefined;
    clock = 0;
    light = #40c8f0;
    hint = "Draw a fish on one of the phones with the mouse: when you stop, it swims away. Real phones can join";
    dir = show.st.unit([0.25, 0.90, 0.35]);
    fish = [];
    bubbles = [];
    live = {};          // what each player draws now, as a picture
    count = 0;
    /// A phone says: done. The drawing becomes a fish
    static drew = function(_i, _drawing)
    {
        if (array_length(_drawing.strokes) == 0) return;
        var _s = surface_create(512, 512), _w = 512 * min(1, _drawing.aspect), _h = _w / _drawing.aspect, _from = bubble_at(_i);
        paint(_s, _drawing);
        array_push(fish, { canvas: _s, x: _from[0], y: _from[1], z: _from[2], side: count & 1 ? -1 : 1, phase: random(6), fast: random_range(1.0, 1.6), home: 1.9 + (count * 1.37) mod 3.6, deep: -1.5 - (count * 1.7) mod 4, turned: 0, born: 0, wide: 1 });
        count++;
        if (array_length(fish) > 14) { surface_free(fish[0].canvas); array_delete(fish, 0, 1); }
        repeat (14) array_push(bubbles, { x: _from[0] + random_range(-1, 1), y: _from[1] + random_range(-1, 1), z: _from[2], size: random_range(0.06, 0.22), v: random_range(1, 2.4) });
        phonecontroller_vibrate(_i, 60);
        phonecontroller_set_layout(_i, phonecontroller_layout_drawing("Draw a fish"), true);
    };
    static paint = function(_s, _drawing)
    {
        surface_set_target(_s);
        draw_clear_alpha(c_white, 0);
        phonecontroller_draw_drawing(_drawing, 0, 0, 512, 512);
        surface_reset_target();
    };
    static bubble_at = function(_i) { return [(_i mod 3 - 1) * 4.5, 5.6 + 0.12 * sin(clock * 1.4 + _i), 0.5]; };
    var _b = vertex_create_buffer(), _n = 24;
    static _order = [0, 1, 2, 2, 1, 3];
    vertex_begin(_b, pw_format());
    for (var _i = 0; _i < _n; _i++) for (var _k = 0; _k < 6; _k++)
    {
        var _u = (_i + _order[_k] mod 2) / _n, _v = _order[_k] div 2;
        vertex_position_3d(_b, _u - 0.5, 0.5 - _v, 0);
        vertex_normal(_b, 0, 0, 1);
        vertex_color(_b, c_white, 1);
        vertex_texcoord(_b, _u, _v);
    }
    vertex_end(_b);
    vertex_freeze(_b);
    strip = _b;
    water = pw_flat([[-16, -5, 0], [16, -5, 0], [-16, 13, 0], [16, 13, 0]], [[0, 1], [1, 1], [0, 0], [1, 0]], [0, 0, 1]);
    var _c = new PwCubes(96, 5, 34);
    for (var _x = 0; _x < 96; _x++) for (var _z = 0; _z < 34; _z++)
    {
        var _h = 1 + floor(1.6 + 1.5 * sin(_x * 0.21 + _z * 0.13) * cos(_z * 0.24)), _q = frac(abs(sin(_x * 127.1 + _z * 311.7) * 43758.5));
        _c.put(_x, 0, _z, 1, _h, 1, merge_color(#f0d8a0, #c89a68, _q * 0.7));
    }
    sand = _c.build();
    weeds = [];
    for (var _i = 0; _i < 3; _i++)
    {
        _c = new PwCubes(11, 34, 7);
        for (var _k = 0; _k < 4; _k++) { var _x = 1 + _k * 2.6, _hh = 16 + (_k * 7 + _i * 5) mod 17; for (var _y = 0; _y < _hh; _y++) _c.put(round(_x + 1.3 * sin(_y * 0.35 + _k + _i)), _y, 3 + (_k & 1), 2, 1, 1, merge_color([ #2f9c5c, #c04a8c, #e88a3c][_i], c_white, _y / _hh * 0.35)); }
        array_push(weeds, _c.build());
    }
    _c = new PwCubes(26, 20, 16);
    for (var _x = 0; _x < 26; _x++) for (var _y = 0; _y < 20; _y++) for (var _z = 0; _z < 16; _z++)
    {
        var _r = sqrt(sqr((_x - 12.5) / 13) + sqr(_y / 19) + sqr((_z - 7.5) / 8)) + 0.10 * sin(_x * 0.9 + _y * 0.7) * sin(_z * 0.8 + _y * 0.5), _hole = sqrt(sqr((_x - 12.5) / 5) + sqr(_y / 9));
        if (_r < 1 && _hole > 1) _c.put(_x, _y, _z, 1, 1, 1, merge_color(#7a6a98, #4a4474, frac(abs(sin(_x * 12.1 + _y * 78.2 + _z * 37.7) * 4375.5))));
    }
    rock = _c.build();

    /// What the fingers of the pretend phones draw: three kinds of fish, stroke by stroke. Points from 0 to 1 of the paper
    static plan_of = function(_kind)
    {
        var _l = [], _a, _p;
        static _inks = [[ #ff8a2e, #ffe08a, #d63b3b], [ #2b9cf0, #a0f0ff, #1f4fb0], [ #e85aa8, #ffd0e8, #8a3cc8], [ #38c070, #e8f58a, #1f7a50], [ #ffc830, #ff6a4a, #c8501f], [ #9a6af0, #7af0e0, #4a2ca0]];
        var _ink = _inks[_kind mod 6], _form = _kind mod 3, _rx = [0.27, 0.33, 0.24][_form], _ry = [0.17, 0.11, 0.21][_form];
        // body: a spiral with a thick pen
        _p = [];
        for (_a = 0; _a <= 360 * 4; _a += 24) { var _k = 0.12 + 0.88 * _a / 1440; array_push(_p, 0.54 + dcos(_a) * _rx * _k, 0.5 + dsin(_a) * _ry * _k); }
        array_push(_l, { color: _ink[0], width: 0.085, points: _p });
        // tail
        _p = [];
        for (_a = 0; _a < 7; _a++) array_push(_p, 0.54 - _rx - 0.02 - 0.15 * (_a mod 2), 0.5 + (_a / 6 - 0.5) * 0.30 * (_a mod 2 == 1 ? 1 : 0.4));
        array_push(_l, { color: _ink[2], width: 0.06, points: _p });
        // fins
        array_push(_l, { color: _ink[2], width: 0.05, points: [0.44, 0.5 - _ry - 0.02, 0.50, 0.5 - _ry - 0.09, 0.58, 0.5 - _ry - 0.10, 0.62, 0.5 - _ry - 0.02] });
        // stripes, spots or scales
        if (_form == 0) for (var _i = 0; _i < 3; _i++) { _p = []; for (_a = 0; _a < 6; _a++) array_push(_p, 0.40 + _i * 0.11 + 0.02 * sin(_a), 0.5 + (_a / 5 - 0.5) * 1.6 * _ry * sqrt(1 - sqr((_i * 0.11 - 0.14) / _rx))); array_push(_l, { color: _ink[1], width: 0.04, points: _p }); }
        if (_form == 1) { _p = []; for (_a = 0; _a < 15; _a++) array_push(_p, 0.28 + _a * 0.035, 0.51 + 0.035 * (_a mod 2 == 1 ? 1 : -1)); array_push(_l, { color: _ink[1], width: 0.03, points: _p }); }
        if (_form == 2) for (var _i = 0; _i < 6; _i++) array_push(_l, { color: _ink[1], width: 0.055, points: [0.40 + (_i mod 3) * 0.10, 0.42 + (_i div 3) * 0.16, 0.405 + (_i mod 3) * 0.10, 0.425 + (_i div 3) * 0.16] });
        // eye and mouth
        var _ex = 0.54 + _rx * 0.66;
        array_push(_l, { color: #ffffff, width: 0.085, points: [_ex, 0.46, _ex + 0.004, 0.462] }, { color: #1b1e28, width: 0.042, points: [_ex + 0.012, 0.462, _ex + 0.014, 0.464] });
        array_push(_l, { color: #1b1e28, width: 0.018, points: [0.54 + _rx * 0.98, 0.545, 0.54 + _rx * 0.86, 0.568, 0.54 + _rx * 0.72, 0.560] });
        return _l;
    };
    static step = function(_dt)
    {
        clock += _dt;
        if (array_length(fish) == 0 && show.all_ready()) for (var _i = 0; _i < 3; _i++)
        {
            // the water isn't empty when the page opens
            var _plan = plan_of(3 + _i);
            for (var _k = 0; _k < array_length(_plan); _k++) _plan[_k].key = _k;
            var _s = surface_create(512, 512);
            paint(_s, { strokes: _plan, aspect: 1 });
            array_push(fish, { canvas: _s, x: _i * 5 - 5, y: 2 + _i, z: -3, side: _i & 1 ? -1 : 1, phase: _i * 2, fast: 1.2, home: 2 + _i * 1.2, deep: -2.5 - _i, turned: _i & 1 ? 180 : 0, born: 2, wide: 1 });
            count++;
        }
        for (var _k = 0; _k < array_length(show.phones); _k++)
        {
            var _p = show.phones[_k];
            if (!_p.ready()) continue;
            if (_p.by_hand)
            {
                if (_p.idle < 2.5) continue;
                _p.flush();
                _p.sim.draw_action("draw", "done");
                _p.by_hand = false;
            }
            if (_p.plan == undefined) { _p.plan = plan_of(_k + _p.turn_nr * 3); _p.turn_nr++; _p.stroke_nr = 0; _p.point_nr = 0; _p.rest = clock < 1 ? _k * 0.55 : 0.5; _p.sheet = []; }
            _p.rest -= _dt;
            if (_p.rest > 0) { _p.fingers[0].tl = 1; continue; }
            if (_p.stroke_nr >= array_length(_p.plan)) { _p.flush(); _p.sim.draw_action("draw", "done"); _p.plan = undefined; _p.fingers[0].tl = 1; continue; }
            var _l = _p.plan[_p.stroke_nr], _first = _p.point_nr == 0;
            _p.line(_l.points[_p.point_nr], _l.points[_p.point_nr + 1], _l.color, _l.width, _first);
            _p.point_nr += 2;
            if (_p.point_nr >= array_length(_l.points)) { _p.point_nr = 0; _p.stroke_nr++; _p.rest = 0.09; }
        }
        for (var _i = 0; _i < array_length(fish); _i++)
        {
            var _f = fish[_i];
            _f.born += _dt;
            var _go = pw_ease(_f.born / 1.5);
            _f.x += _f.side * _f.fast * (1 + 0.4 * sin(clock * 1.7 + _f.phase)) * _dt * _go * 1.5;
            _f.y = lerp(_f.y, _f.home + 0.5 * sin(clock * 0.9 + _f.phase), (1 - exp(-1.1 * _dt)) * _go);
            _f.z = lerp(_f.z, _f.deep, (1 - exp(-0.9 * _dt)) * _go);
            if (abs(_f.x) > 7.2 - _f.z * 0.4) _f.side = -sign(_f.x);
            _f.turned = lerp(_f.turned, _f.side > 0 ? 0 : 180, 1 - exp(-3.5 * _dt));
        }
        if (random(1) < _dt * 7) array_push(bubbles, { x: random_range(-8, 8), y: 0, z: random_range(-5, 1), size: random_range(0.05, 0.2), v: random_range(1, 2) });
        for (var _i = array_length(bubbles) - 1; _i >= 0; _i--) { bubbles[_i].y += bubbles[_i].v * _dt; bubbles[_i].x += 0.3 * sin(clock * 3 + _i) * _dt; if (bubbles[_i].y > 9) array_delete(bubbles, _i, 1); }
    };
    /// The drawings that grow right now, read from the players
    static before_picture = function()
    {
        var _all = phonecontroller_get_players();
        for (var _k = 0; _k < min(3, array_length(_all)); _k++)
        {
            var _key = string(_all[_k]);
            if (!struct_exists(live, _key) || !surface_exists(live[$ _key])) live[$ _key] = surface_create(512, 512);
            paint(live[$ _key], phonecontroller_get_drawing(_all[_k], "draw") ?? { strokes: [], aspect: 1 });
        }
    };
    static sun = function() { return [[0, 2, -2], dir, 13, 40, 0.8]; };
    static things = function(_shadow)
    {
        st.tint(c_white, 0);
        st.place(0, -0.9, -2.5, 0.24);
        st.draw(sand);
        st.place(-5.4, -0.2, -4.2, 0.24, 15);
        st.draw(rock);
        st.place(6.2, -0.2, -5.6, 0.30, -25);
        st.draw(rock);
        for (var _i = 0; _i < 9; _i++)
        {
            var _x = -8.2 + _i * 2.05 + 0.6 * sin(_i * 7), _z = -3.6 + 2.6 * sin(_i * 2.6);
            st.place(_x, -0.25, _z, 0.085 + 0.03 * (_i mod 3), _i * 40, 1, 0.16 * sin(clock * 1.2 + _i));
            st.draw(weeds[_i mod 3]);
        }
    };
    static scene = function(_step)
    {
        st.camera([0.8 * sin(clock * 0.3), 3.9, 11.0], [0, 3.7, 0], 1.9, 0.3, 200);
        st.lamps([[0, 9, 0, 12, #80f0ff, 0.9]]);
        st.color4("u_back", #08577c, 0.0016);
        st.color4("u_low", #0c3a5c, 0);
        st.color4("u_high", #3aa8c8, 0);
        st.color4("u_sun_color", #d8ffff, 0);
        gpu_set_zwriteenable(false);
        st.set("u_job", 8, clock, 0, 0);
        st.place(0, 0, -9, 1.35);
        st.draw(water);
        gpu_set_zwriteenable(true);
        st.set("u_job", 1, clock, 0.05, _step);
        things(false);
        // ---- the drawings swim: the far ones first
        array_sort(fish, function(_a, _b) { return _a.z - _b.z; });
        gpu_set_blendenable(true);
        gpu_set_blendmode(bm_normal);
        gpu_set_zwriteenable(false);
        gpu_set_tex_filter(true);
        st.set("u_job", 6, clock, 0, 0);
        for (var _i = 0; _i < array_length(fish); _i++)
        {
            var _f = fish[_i];
            if (!surface_exists(_f.canvas)) continue;
            st.tint(merge_color(c_white, #6ad0e8, clamp(-_f.z * 0.09, 0, 0.6)), 1);
            st.set("u_swim", 0.15, -clock * 9 + _f.phase);
            st.place(_f.x, _f.y, _f.z, lerp(3.0, 3.5, pw_ease(_f.born)), _f.turned);
            vertex_submit(strip, pr_trianglelist, surface_get_texture(_f.canvas));
        }
        st.set("u_swim", 0);
        // ---- what is being drawn hangs in a large bubble
        var _all = struct_get_names(live);
        gpu_set_tex_filter(false);
        gpu_set_blendmode_ext(bm_inv_dest_colour, bm_one);
        st.set("u_job", 1, clock, 0.22, _step);
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            var _i = real(_all[_k]), _at = bubble_at(_i);
            st.tint(merge_color(phonecontroller_get_color(_i), c_black, 0.88), 0.05);
            st.place(_at[0], _at[1] - 1.55, _at[2] - 0.3, 3.1, 0, 1 + 0.02 * sin(clock * 3 + _k));
            st.draw(show.ball);
        }
        gpu_set_blendmode(bm_normal);
        gpu_set_tex_filter(true);
        st.set("u_job", 6, clock, 0, 0);
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            var _i = real(_all[_k]), _at = bubble_at(_i);
            if (!surface_exists(live[$ _all[_k]])) continue;
            st.tint(c_white, 1);
            st.place(_at[0], _at[1], _at[2], 3.0);
            vertex_submit(strip, pr_trianglelist, surface_get_texture(live[$ _all[_k]]));
        }
        gpu_set_tex_filter(false);
        gpu_set_blendmode_ext(bm_inv_dest_colour, bm_one);
        st.set("u_job", 1, clock, 0.22, _step);
        for (var _i = 0; _i < array_length(bubbles); _i++)
        {
            var _b = bubbles[_i];
            st.tint(#103848, 0.1);
            st.place(_b.x, _b.y, _b.z, _b.size);
            st.draw(show.ball);
        }
        gpu_set_blendmode(bm_normal);
        gpu_set_blendenable(false);
        gpu_set_zwriteenable(true);
    };
    static clean = function()
    {
        for (var _i = 0; _i < array_length(fish); _i++) if (surface_exists(fish[_i].canvas)) surface_free(fish[_i].canvas);
        var _keys = struct_get_names(live);
        for (var _i = 0; _i < array_length(_keys); _i++) if (surface_exists(live[$ _keys[_i]])) surface_free(live[$ _keys[_i]]);
        var _all = [strip, water, sand, rock, weeds[0], weeds[1], weeds[2]];
        for (var _i = 0; _i < array_length(_all); _i++) vertex_delete_buffer(_all[_i]);
    };
}

/// Sixty-four phones: each tap makes one of the sixty-four on the stand hop and shine
function PwStand(_show) constructor
{
    show = _show;
    st = undefined;
    clock = 0;
    light = #b090ff;
    hint = "64 phones. Touch one: its bird hops. Real phones can join when one of these has left";
    dir = show.st.unit([-0.35, 0.72, 0.60]);
    birds = array_create(64);
    for (var _i = 0; _i < 64; _i++) birds[_i] = { y: 0, vy: 0, lit: 0, flat: 1 };
    picture = 0;
    picture_color = #ff3f78;
    static drew = function(_i, _d) {};
    models = [];
    for (var _i = 0; _i < 2; _i++)
    {
        // a round bird that looks at us
        var _c = new PwCubes(16, 16, 12), _t = CUBE_TINT;
        for (var _x = 0; _x < 16; _x++) for (var _y = 1; _y < 14; _y++) for (var _z = 0; _z < 12; _z++) if (sqr((_x - 7.5) / 6.2) + sqr((_y - 7) / 6.4) + sqr((_z - 5.5) / 5.4) < 1) _c.put(_x, _y, _z, 1, 1, 1, _y < 6 && _z > 7 ? #ffffff : #dcdcdc, _t);
        _c.put(4, 8, 10, 3, 3, 1, #ffffff).put(9, 8, 10, 3, 3, 1, #ffffff).put(5, 8, 11, 1, 2, 1, #15131c).put(10, 8, 11, 1, 2, 1, #15131c).put(7, 6, 10, 2, _i ? 1 : 2, 2, #ffa030);
        if (_i) _c.put(7, 5, 10, 2, 1, 1, #a02840);
        _c.put(7, 13, 5, 2, 2, 2, #ffffff, _t).put(5, 0, 5, 2, 1, 3, #ffa030).put(9, 0, 5, 2, 1, 3, #ffa030);
        if (_i) _c.put(0, 8, 4, 2, 5, 3, #e8e8e8, _t).put(14, 8, 4, 2, 5, 3, #e8e8e8, _t);
        else _c.put(1, 4, 4, 1, 5, 4, #b8b8b8, _t).put(14, 4, 4, 1, 5, 4, #b8b8b8, _t);
        array_push(models, _c.build());
    }
    var _c = new PwCubes(118, 12, 12);
    _c.put(0, 0, 0, 118, 12, 12, #3a3460).put(0, 11, 11, 118, 1, 1, #ffd890, CUBE_GLOW);
    bench = _c.build();
    wall = pw_flat([[-30, -4, 0], [30, -4, 0], [-30, 24, 0], [30, 24, 0]], [[1, 0], [1, 0], [1, 0], [1, 0]], [0, 0, 1]);
    /// Which of the 64 tap now: waves, rings and a heart
    static wanted = function(_x, _y, _t)
    {
        static _heart = ["01100110", "11111111", "11111111", "11111111", "01111110", "00111100", "00011000", "00000000"];
        static _smile = ["00000000", "01100110", "01100110", "00000000", "10000001", "11000011", "01111110", "00111100"];
        var _part = floor(_t / 4) mod 4, _q = _t - floor(_t / 4) * 4;
        if (_part == 0) return frac(_q * 1.0 - (_x + _y) * 0.075) < 0.10;
        if (_part == 1) return frac(_q * 1.25 - point_distance(_x, _y, 3.5, 3.5) * 0.13) < 0.12;
        if (_part == 2) return frac(_q * 2) < 0.16 && string_char_at(_heart[_y], _x + 1) == "1";
        return frac(_q * 2) < 0.16 && string_char_at(_smile[_y], _x + 1) == "1";
    };
    static step = function(_dt)
    {
        clock += _dt;
        // while the birds show a picture, its own stay lit between two hops and the others go dark
        var _part = floor(clock / 4) mod 4;
        picture = lerp(_part >= 2 ? 1 : 0, picture, exp(-6 * _dt));
        if (_part >= 2) picture_color = _part == 2 ? #ff3f78 : #ffcf30;
        for (var _i = 0; _i < 64; _i++)
        {
            var _b = birds[_i];
            _b.lit *= exp(-lerp(4.5, 1.1, picture) * _dt);
            _b.flat = lerp(1, _b.flat, exp(-9 * _dt));
            if (phonecontroller_button_check_pressed(_i, "buzz")) { _b.vy = 5.2; _b.lit = 1; _b.flat = 1.25; }
            if (_b.vy != 0 || _b.y > 0)
            {
                _b.vy -= 19 * _dt;
                _b.y += _b.vy * _dt;
                if (_b.y <= 0) { _b.y = 0; _b.vy = 0; _b.flat = 0.72; }
            }
        }
        for (var _i = 0; _i < array_length(show.phones); _i++)
        {
            var _p = show.phones[_i];
            if (!_p.ready() || _p.held > 0) continue;
            _p.hover("buzz", 0);
            // the phones stand as the birds do: the first row is at the back
            var _n = _p.sim.player;
            if (wanted(_n mod 8, 7 - _n div 8, clock)) _p.press("buzz");
        }
    };
    static before_picture = function() {};
    static sun = function() { return [[0, 4, -2], dir, 11, 40, 0.8]; };
    static things = function(_shadow)
    {
        for (var _r = 0; _r < 8; _r++)
        {
            st.tint(c_white, 0);
            st.place(0, _r * 1.02 - 1.15, -_r * 1.10, 0.096);
            st.draw(bench);
            for (var _x = 0; _x < 8; _x++)
            {
                var _b = birds[_r * 8 + _x], _c = phonecontroller_player_exists(_r * 8 + _x) ? phonecontroller_get_color(_r * 8 + _x) : c_gray;
                _c = merge_color(_c, picture_color, picture * min(1, _b.lit * 2));
                st.tint(merge_color(merge_color(_c, #2a2448, lerp(0.25, 0.86, picture)), _c, min(1, _b.lit * 1.6)), 0.95 * _b.lit);
                st.place((_x - 3.5) * 1.36, _r * 1.02 + _b.y, -_r * 1.10, 0.076, 5 * sin(clock * 2 + _x * 2 + _r), _b.flat);
                st.draw(models[_b.y > 0.05 ? 1 : 0]);
            }
        }
    };
    static scene = function(_step)
    {
        st.camera([0.7 * sin(clock * 0.4), 6.6, 9.4], [0, 3.35, -2.0], 1.9, 0.3, 200);
        st.lamps([[-7, 7, 3, 13, #ff70c0, 0.8], [7, 7, 3, 13, #60b0ff, 0.8]]);
        st.color4("u_back", #1a1236, 0.0010);
        st.color4("u_low", #1c1838, 0);
        st.color4("u_high", #46427e, 0);
        st.color4("u_sun_color", #ffe8d8, 0);
        st.set("u_job", 1, clock, 0.05, _step);
        st.tint(#3c2f86, 0);
        st.place(0, 0, -9.5, 1);
        st.draw(wall);
        st.tint(#332860, 0);
        st.place(0, -0.12, 0, 1);
        st.draw(show.floor_mesh);
        things(false);
    };
    static clean = function() { var _all = [models[0], models[1], bench, wall]; for (var _i = 0; _i < array_length(_all); _i++) vertex_delete_buffer(_all[_i]); };
}
