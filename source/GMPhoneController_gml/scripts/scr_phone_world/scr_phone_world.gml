// What the pages "Ice", "Aquarium" and "Sixty-four" are drawn with: models made of cubes, a camera, shadows, the glow around lights, film clips.

/// A film clip: GMPHONE_SHOW=<name>[-<keep one picture in N>] writes 60 pictures a second to the folder gmphone_show in the save folder
/// (raw RGBA, 1920 x 1080; with -N PNG)
function PwReel(_text) constructor
{
    var _p = string_split(_text, "-");
    name = _p[0];
    every = array_length(_p) > 1 ? real(_p[1]) : 0;
    nr = 0;
    small = -1;
    if (directory_exists("gmphone_show")) directory_destroy("gmphone_show");
    directory_create("gmphone_show");
    static time = function() { return nr / 60; };
    static keep = function(_surface)
    {
        var _name = "gmphone_show/" + string_replace_all(string_format(nr, 4, 0), " ", "0");
        nr++;
        if (every > 0 && (nr - 1) mod every > 0) return;
        if (!surface_exists(small)) small = surface_create(1920, 1080);
        surface_set_target(small);
        gpu_set_tex_filter(true);
        gpu_set_blendenable(false);
        draw_surface_stretched(_surface, 0, 0, 1920, 1080);
        gpu_set_blendenable(true);
        gpu_set_tex_filter(false);
        surface_reset_target();
        if (every > 0) { surface_save(small, _name + ".png"); return; }
        var _b = buffer_create(1920 * 1080 * 4, buffer_fixed, 1);
        buffer_get_surface(_b, small, 0);
        buffer_save(_b, _name + ".raw");
        buffer_delete(_b);
    };
    static finish = function()
    {
        var _b = buffer_create(1, buffer_fixed, 1);
        buffer_save(_b, "gmphone_show/done");
        buffer_delete(_b);
        show_debug_message("clip done");
        game_end();
    };
}

/// The widest picture that this graphics card draws in less than 26 ms
function pw_best_width(_sizes, _draw)
{
    surface_getpixel(_draw(320), 2, 2);             // the first picture also makes the shader ready
    var _t0 = get_timer(), _s = -1;
    repeat (4) _s = _draw(480);
    surface_getpixel(_s, 2, 2);
    var _ms = (get_timer() - _t0) / 4000, _best = _sizes[0];
    for (var _i = 1; _i < array_length(_sizes); _i++) if (_ms * sqr(_sizes[_i] / 480) < 26) _best = _sizes[_i];
    return _best;
}

// ------------------------------------------------------------------------------------------------------------- models made of cubes

#macro CUBE_TINT 0x1000000     // a cube that takes the colour of the one who wears it: the colour is only its lightness
#macro CUBE_GLOW 0x2000000

function pw_format()
{
    static _f = undefined;
    if (_f == undefined)
    {
        vertex_format_begin();
        vertex_format_add_position_3d();
        vertex_format_add_normal();
        vertex_format_add_color();
        vertex_format_add_texcoord();
        _f = vertex_format_end();
    }
    return _f;
}
/// One side of a cube. _x, _y, _z: its middle; _n: where it looks; _h: half its size; _open: how open each of its four corners is
function pw_side(_to, _x, _y, _z, _nx, _ny, _nz, _h, _color, _alpha, _open, _glow)
{
    // two directions along the side
    var _ux = _ny != 0 || _nz != 0 ? 1 : 0, _uz = _nx != 0 ? 1 : 0, _vy = _ny == 0 ? 1 : 0, _vz = _ny != 0 ? 1 : 0;
    static _order = [0, 1, 2, 2, 1, 3];
    static _flip = [1, 3, 0, 0, 3, 2];
    var _list = _open[0] + _open[3] < _open[1] + _open[2] ? _order : _flip;
    for (var _i = 0; _i < 6; _i++)
    {
        var _k = _list[_i], _a = (_k mod 2) * 2 - 1, _b = (_k div 2 mod 2) * 2 - 1;
        vertex_position_3d(_to, _x + _ux * _a * _h, _y + _vy * _b * _h, _z + (_uz * _a + _vz * _b) * _h);
        vertex_normal(_to, _nx, _ny, _nz);
        vertex_color(_to, _color, _alpha);
        vertex_texcoord(_to, _open[_k], _glow);
    }
}

/// A box of cubes to draw in
function PwCubes(_w, _h, _d) constructor
{
    w = _w;
    h = _h;
    d = _d;
    cells = array_create(_w * _h * _d, -1);
    static put = function(_x, _y, _z, _w, _h, _d, _color, _flags = 0)
    {
        for (var _k = max(0, _z); _k < min(d, _z + _d); _k++) for (var _j = max(0, _y); _j < min(h, _y + _h); _j++) for (var _i = max(0, _x); _i < min(w, _x + _w); _i++)
            cells[_i + w * (_j + h * _k)] = _color < 0 ? -1 : _color + _flags;
        return self;
    };
    static get = function(_x, _y, _z)
    {
        if (_x < 0 || _y < 0 || _z < 0 || _x >= w || _y >= h || _z >= d) return -1;
        return cells[_x + w * (_y + h * _z)];
    };
    /// Its sides that can be seen. The model stands on y = 0 in the middle of x and z
    static build = function()
    {
        static _around = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]];
        var _to = vertex_create_buffer(), _open = [1, 1, 1, 1], _x, _y, _z, _s, _i, _c, _n, _ux, _uz, _vy, _vz, _px, _py, _pz, _s1, _s2, _s3, _a, _b;
        vertex_begin(_to, pw_format());
        for (_z = 0; _z < d; _z++) for (_y = 0; _y < h; _y++) for (_x = 0; _x < w; _x++)
        {
            _c = cells[_x + w * (_y + h * _z)];
            if (_c < 0) continue;
            for (_s = 0; _s < 6; _s++)
            {
                _n = _around[_s];
                _px = _x + _n[0];
                _py = _y + _n[1];
                _pz = _z + _n[2];
                if (get(_px, _py, _pz) >= 0) continue;
                _ux = _s > 1 ? 1 : 0;
                _uz = 1 - _ux;
                _vz = _s == 2 || _s == 3 ? 1 : 0;
                _vy = 1 - _vz;
                for (_i = 0; _i < 4; _i++)
                {
                    _a = (_i mod 2) * 2 - 1;
                    _b = (_i div 2 mod 2) * 2 - 1;
                    _s1 = get(_px + _ux * _a, _py, _pz + _uz * _a) >= 0 ? 1 : 0;
                    _s2 = get(_px, _py + _vy * _b, _pz + _vz * _b) >= 0 ? 1 : 0;
                    _s3 = get(_px + _ux * _a, _py + _vy * _b, _pz + _uz * _a + _vz * _b) >= 0 ? 1 : 0;
                    _open[_i] = 1 - 0.20 * (_s1 + _s2 + _s3);
                }
                pw_side(_to, _x + 0.5 - w / 2 + _n[0] / 2, _y + 0.5 + _n[1] / 2, _z + 0.5 - d / 2 + _n[2] / 2, _n[0], _n[1], _n[2], 0.5,
                    _c & 0xFFFFFF, _c & CUBE_TINT ? 0 : 1, _open, _c & CUBE_GLOW ? 1 : 0);
            }
        }
        vertex_end(_to);
        vertex_freeze(_to);
        return _to;
    };
}

// --------------------------------------------------------------------------------------------------------------------------- the camera

/// Draws models with shd_phone_world
function PwStage() constructor
{
    shader = shd_phone_world;
    at = {};
    flip = os_type == os_windows && os_browser == browser_not_a_browser ? 1 : -1;
    static set = function(_name, _a, _b = 0, _c = 0, _d = 0)
    {
        if (!variable_struct_exists(at, _name)) at[$ _name] = shader_get_uniform(shader, _name);
        shader_set_uniform_f(at[$ _name], _a, _b, _c, _d);
    };
    static set3 = function(_name, _v)
    {
        if (!variable_struct_exists(at, _name)) at[$ _name] = shader_get_uniform(shader, _name);
        shader_set_uniform_f(at[$ _name], _v[0], _v[1], _v[2]);
    };
    static set_list = function(_name, _list)
    {
        if (!variable_struct_exists(at, _name)) at[$ _name] = shader_get_uniform(shader, _name);
        shader_set_uniform_f_array(at[$ _name], _list);
    };
    static unit = function(_v)
    {
        var _l = sqrt(_v[0] * _v[0] + _v[1] * _v[1] + _v[2] * _v[2]);
        return [_v[0] / _l, _v[1] / _l, _v[2] / _l];
    };
    static cross = function(_a, _b) { return [_a[1] * _b[2] - _a[2] * _b[1], _a[2] * _b[0] - _a[0] * _b[2], _a[0] * _b[1] - _a[1] * _b[0]]; };
    /// _long: 1 = 90 degrees from top to bottom, 2 = nearer
    static camera = function(_eye, _look, _long, _near, _far, _roll = 0)
    {
        var _f = unit([_look[0] - _eye[0], _look[1] - _eye[1], _look[2] - _eye[2]]), _r = unit(cross(_f, [_roll, 1, 0])), _u = cross(_r, _f);
        set("u_eye", _eye[0], _eye[1], _eye[2], 0);
        set3("u_right", _r);
        set3("u_up", _u);
        set3("u_ahead", _f);
        set("u_lens", _long * 9 / 16, _long * flip, _near, _far);
        set("u_mirror", 1);
    };
    /// The sun's picture of a place, for the shadows
    static sun = function(_middle, _to_sun, _size, _deep)
    {
        var _f = [-_to_sun[0], -_to_sun[1], -_to_sun[2]], _r = unit(cross(_f, [0, 1, 0])), _u = cross(_r, _f);
        set3("u_sun_at", _middle);
        set3("u_sun_right", _r);
        set3("u_sun_up", _u);
        set3("u_sun_ahead", _f);
        set3("u_sun_lens", [1 / _size, 1 / _size, 1 / _deep]);
        return { at: _middle, right: _r, up: _u, ahead: _f, size: _size, deep: _deep };
    };
    /// The camera stands where the sun is
    static as_sun = function(_s)
    {
        set("u_eye", _s.at[0], _s.at[1], _s.at[2], 1);
        set3("u_right", _s.right);
        set3("u_up", _s.up);
        set3("u_ahead", _s.ahead);
        set("u_lens", 1 / _s.size, flip / _s.size, 1 / _s.deep, 0);
        set("u_mirror", 1);
    };
    static place = function(_x, _y, _z, _scale, _turn = 0, _flat = 1, _lean = 0)
    {
        set("u_place", _x, _y, _z, _scale);
        set("u_turn", dcos(_turn), dsin(_turn), _flat, _lean);
    };
    static tint = function(_color, _glow = 0) { set("u_tint", color_get_red(_color) / 255, color_get_green(_color) / 255, color_get_blue(_color) / 255, _glow); };
    static draw = function(_model) { vertex_submit(_model, pr_trianglelist, -1); };
    /// Turned towards the sky or to a side, before it is turned around the y axis. In degrees
    static tip = function(_pitch, _roll = 0) { set("u_tip", dcos(_pitch), dsin(_pitch), dcos(_roll), dsin(_roll)); };
    static stretch = function(_x, _y, _z) { set("u_stretch", _x, _y, _z); };
    /// Eight small lights at most: [x, y, z, how far it reaches, color, how strong]
    static lamps = function(_list)
    {
        var _a = array_create(32, 0), _b = array_create(32, 0);
        for (var _i = 0; _i < min(8, array_length(_list)); _i++)
        {
            var _l = _list[_i], _k = _i * 4;
            for (var _j = 0; _j < 4; _j++) _a[_k + _j] = _l[_j];
            _b[_k] = color_get_red(_l[4]) / 255 * _l[5];
            _b[_k + 1] = color_get_green(_l[4]) / 255 * _l[5];
            _b[_k + 2] = color_get_blue(_l[4]) / 255 * _l[5];
        }
        set_list("u_lamp", _a);
        set_list("u_lamp_color", _b);
    };
    static color4 = function(_name, _color, _w = 0) { set(_name, color_get_red(_color) / 255, color_get_green(_color) / 255, color_get_blue(_color) / 255, _w); };
}

/// One flat side: four places, in rows. _extra: what the shader gets there
function pw_flat(_p, _extra, _n = [0, 1, 0], _alpha = 0)
{
    var _to = vertex_create_buffer(), _order = [0, 1, 2, 2, 1, 3];
    vertex_begin(_to, pw_format());
    for (var _i = 0; _i < 6; _i++)
    {
        var _k = _order[_i], _a = _p[_k], _e = _extra[_k];
        vertex_position_3d(_to, _a[0], _a[1], _a[2]);
        vertex_normal(_to, _n[0], _n[1], _n[2]);
        vertex_color(_to, c_white, _alpha);
        vertex_texcoord(_to, _e[0], _e[1]);
    }
    vertex_end(_to);
    vertex_freeze(_to);
    return _to;
}

/// Adds the glow of its lights to a picture
function PwGlow() constructor
{
    parts = [-1, -1, -1];
    static paint = function(_from, _to, _w, _h, _job, _a, _b, _c, _sx, _sy)
    {
        surface_set_target(_to);
        shader_set(shd_phone_glow);
        shader_set_uniform_f(shader_get_uniform(shd_phone_glow, "u_job"), _job, _a, _b, _c);
        shader_set_uniform_f(shader_get_uniform(shd_phone_glow, "u_step"), _sx, _sy);
        // in the other jobs the second picture is not used, but a browser draws nothing while it is the one drawn into
        texture_set_stage(shader_get_sampler_index(shd_phone_glow, "u_soft"), surface_get_texture(_job == 2 ? parts[0] : _from));
        if (_job == 2)
        {
            gpu_set_tex_filter_ext(shader_get_sampler_index(shd_phone_glow, "u_soft"), true);
        }
        draw_surface_stretched(_from, 0, 0, _w, _h);
        shader_reset();
        surface_reset_target();
    };
    /// Returns the finished picture
    static add = function(_from, _strong, _dark, _time)
    {
        var _w = surface_get_width(_from), _h = surface_get_height(_from), _sw = max(16, _w div 4), _sh = max(16, _h div 4);
        for (var _i = 0; _i < 3; _i++)
        {
            var _iw = _i < 2 ? _sw : _w, _ih = _i < 2 ? _sh : _h;
            if (surface_exists(parts[_i]) && surface_get_width(parts[_i]) != _iw) surface_free(parts[_i]);
            if (!surface_exists(parts[_i])) parts[_i] = surface_create(_iw, _ih);
        }
        gpu_set_blendenable(false);
        gpu_set_tex_filter(true);
        paint(_from, parts[0], _sw, _sh, 0, 0, 0, 0, 0, 0);
        for (var _i = 0; _i < 2; _i++)
        {
            var _k = (1 + _i * 1.6) * _sh / 270;
            paint(parts[0], parts[1], _sw, _sh, 1, 0, 0, 0, _k * 1.5 / _sw, 0);
            paint(parts[1], parts[0], _sw, _sh, 1, 0, 0, 0, 0, _k * 1.5 / _sh);
        }
        paint(_from, parts[2], _w, _h, 2, _strong, frac(_time), _dark, 0, 0);
        gpu_set_tex_filter(false);
        gpu_set_blendenable(true);
        return parts[2];
    };
    static free = function() { for (var _i = 0; _i < 3; _i++) if (surface_exists(parts[_i])) surface_free(parts[_i]); };
}
function pw_ease(_t) { _t = clamp(_t, 0, 1); return _t * _t * (3 - 2 * _t); }

/// A smooth ball of size 1 that stands on y = 0
function pw_ball()
{
    var _to = vertex_create_buffer(), _n = 28, _m = 18;
    static _order = [0, 1, 2, 2, 1, 3];
    vertex_begin(_to, pw_format());
    for (var _i = 0; _i < _n; _i++) for (var _j = 0; _j < _m; _j++) for (var _k = 0; _k < 6; _k++)
    {
        var _a = (_i + _order[_k] mod 2) / _n * 360, _b = (_j + (_order[_k] div 2)) / _m * 180 - 90, _x = dcos(_a) * dcos(_b), _y = dsin(_b), _z = dsin(_a) * dcos(_b);
        vertex_position_3d(_to, _x * 0.5, _y * 0.5 + 0.5, _z * 0.5);
        vertex_normal(_to, _x, _y, _z);
        vertex_color(_to, c_white, 0);
        vertex_texcoord(_to, 1, 0);
    }
    vertex_end(_to);
    vertex_freeze(_to);
    return _to;
}
/// A soft ring: nothing at _in, strongest at _mid, nothing at _out
function pw_ring(_x, _y, _in, _mid, _out, _color, _alpha)
{
    for (var _k = 0; _k < 2; _k++)
    {
        var _far = _k ? _out : _in;
        draw_primitive_begin(pr_trianglestrip);
        for (var _i = 0; _i <= 48; _i++)
        {
            var _c = dcos(_i * 7.5), _s = dsin(_i * 7.5);
            draw_vertex_color(_x + _c * _mid, _y + _s * _mid, _color, _alpha);
            draw_vertex_color(_x + _c * _far, _y + _s * _far, _color, 0);
        }
        draw_primitive_end();
    }
}

/// What every 3D page does the same way: surfaces, shadows, the glow, and the largest picture the computer draws in time
function PwView(_reel) constructor
{
    reel = _reel;
    stage = new PwStage();
    glow = new PwGlow();
    canvas = -1;
    shade = -1;
    wide = 0;
    page = undefined;
    /// _page has things(shadow), scene(stage), sun() -> [middle, direction, size, depth]
    static picture = function(_pixels)
    {
        var _size = wide == 0 || wide > 900 ? 2048 : 1024, _st = stage, _sun = page.sun();
        if (surface_exists(canvas) && surface_get_width(canvas) != _pixels) surface_free(canvas);
        if (!surface_exists(canvas)) canvas = surface_create(_pixels, round(_pixels * 9 / 16));
        if (surface_exists(shade) && surface_get_width(shade) != _size) surface_free(shade);
        if (!surface_exists(shade)) shade = surface_create(_size, _size);
        gpu_set_cullmode(cull_noculling);
        gpu_set_blendenable(false);
        gpu_set_ztestenable(true);
        gpu_set_zwriteenable(true);
        surface_set_target(shade);
        draw_clear(c_white);
        shader_set(shd_phone_world);
        // a browser draws nothing into the shadow while it is still set as a texture from the picture before
        if (surface_exists(glow.parts[0])) texture_set_stage(shader_get_sampler_index(shd_phone_world, "u_map"), surface_get_texture(glow.parts[0]));
        _st.as_sun(_st.sun(_sun[0], _sun[1], _sun[2], _sun[3]));
        _st.set("u_job", 2, 0, 0, 0);
        _st.tip(0);
        _st.stretch(1, 1, 1);
        _st.set("u_middle", 0);
        _st.set("u_swim", 0);
        _st.set("u_north", 0);
        page.things(true);
        shader_reset();
        surface_reset_target();
        surface_set_target(canvas);
        draw_clear(c_black);
        shader_set(shd_phone_world);
        _st.sun(_sun[0], _sun[1], _sun[2], _sun[3]);
        _st.set("u_sun", _sun[1][0], _sun[1][1], _sun[1][2], _sun[4]);
        _st.tip(0);
        _st.stretch(1, 1, 1);
        _st.set("u_middle", 0);
        _st.set("u_swim", 0);
        _st.set("u_north", 0);
        texture_set_stage(shader_get_sampler_index(shd_phone_world, "u_map"), surface_get_texture(shade));
        gpu_set_tex_filter_ext(shader_get_sampler_index(shd_phone_world, "u_map"), false);
        page.scene(1 / _size);
        gpu_set_ztestenable(false);
        gpu_set_zwriteenable(false);
        gpu_set_blendmode(bm_normal);
        gpu_set_blendenable(true);
        shader_reset();
        surface_reset_target();
        return glow.add(canvas, 0.62, 0.6, page.clock);
    };
    static draw = function()
    {
        if (wide == 0) wide = reel != undefined ? 3840 : pw_best_width([480, 640, 960, 1280, 1920], method(self, function(_p) { return picture(_p); }));
        var _p = picture(wide);
        if (reel != undefined) { reel.keep(_p); return; }
        gpu_set_tex_filter(true);
        draw_surface_stretched(_p, 0, 0, display_get_gui_width(), display_get_gui_height());
        gpu_set_tex_filter(false);
    };
    static free = function()
    {
        glow.free();
        if (surface_exists(canvas)) surface_free(canvas);
        if (surface_exists(shade)) surface_free(shade);
    };
}
