// Demo: Phone Party, three small games for 2 to 8 phones. The TV has no controls: everything happens on the phones.
//   1 Sumo    stick + button, vibration        2 Lone card   a private hand      3 Doodle   text, drawing and votes
// What the game knows about a player is in phonecontroller_get_player(i).data, so a phone that comes back goes on where it was.

/// @param {Bool} _fast shorter waits, for the autotest
function PhoneParty(_fast = false) constructor
{
    fast = _fast;
    phase = "";       // enter_<phase>, step_<phase> and draw_<phase> below
    clock = 0;        // seconds left in this phase
    passed = 0;       // seconds since it began
    message = "";
    bots = [];
    sparks = [];
    shown = {};       // the names of the phases so far
    ring = 300;
    turn = 0;
    winner = -1;
    order = [];

    // ------------------------------------------------------------------------------------------------ what phones do
    joined = function(_i)
    {
        phonecontroller_get_player(_i).data = { points: 0, gain: 0, ready: false, playing: false };
        if (phase == "lobby") phonecontroller_set_layout(_i, lobby_layout(false));
        else phonecontroller_set_layout(_i, phonecontroller_layout_message("You're in!\nYou play from the next game."));
        phonecontroller_vibrate(_i, 60);
    };
    wrote = function(_i, _control, _text)
    {
        var _d = data(_i);
        if (phase != "write" || !_d.playing || string_trim(_text) == "") return;
        _d.word = string_trim(_text);
        wait_screen(_i, "Good one!\nWaiting for the others...");
    };
    played = function(_i, _control, _cards)
    {
        var _d = data(_i);
        if (phase == "cards" && _d.playing && _d.card == 0) play_card(_i, real(_cards[0]));
    };
    drew = function(_i, _control, _drawing)
    {
        var _d = data(_i);
        if (phase != "draw" || !_d.playing) return;
        _d.finished = true;
        phonecontroller_show_message(_i, "Done! You can keep drawing.", 2);
    };

    // ------------------------------------------------------------------------------------------------ helpers
    static lobby_layout = function(_ready)
    {
        return { title: "Phone Party", controls: [
            { type: "label", id: "hint", text: _ready ? "Waiting for everybody..." : "Are you ready?", x: 5, y: 4, w: 90, h: 20 },
            { type: "button", id: "ready", text: _ready ? "READY!" : "I'M READY", color: _ready ? #2FA84F : "player", x: 10, y: 28, w: 80, h: 60 }] };
    };
    static wait_screen = function(_i, _text) { phonecontroller_set_layout(_i, phonecontroller_layout_message(_text)); };
    static data = function(_i) { return phonecontroller_get_player(_i).data; };
    static playing = function() { return array_filter(phonecontroller_get_players(), function(_i) { return data(_i).playing; }); };
    /// Has everybody who can still act done it? Lost phones are not waited for
    static all_done = function(_done)
    {
        var _all = playing();
        for (var _k = 0; _k < array_length(_all); _k++) if (phonecontroller_is_connected(_all[_k]) && !_done(data(_all[_k]))) return false;
        return true;
    };
    static go = function(_phase, _seconds = 0)
    {
        phase = _phase;
        struct_set(shown, _phase, true);
        clock = fast ? _seconds / 6 : _seconds;
        passed = 0;
        self[$ "enter_" + _phase]();
    };
    /// Everybody who is here plays, also those who joined during the last game
    static begin_game = function()
    {
        var _all = phonecontroller_get_players();
        for (var _k = 0; _k < array_length(_all); _k++) { var _d = data(_all[_k]); _d.playing = true; _d.gain = 0; }
    };
    static award = function(_i, _points) { var _d = data(_i); _d.points += _points; _d.gain += _points; };

    /// A pretend phone that plays by itself
    static add_bot = function()
    {
        static _names = ["Robo", "Zip", "Dot", "Bix", "Nana", "Pog", "Uli", "Kit"];
        if (array_length(bots) >= 8) return;
        var _bot = phonecontroller_sim_create({ name: _names[array_length(bots)] + " (bot)" });
        _bot.think = random(1);
        _bot.did = -1;
        array_push(bots, _bot);
    };
    static step_bots = function(_dt)
    {
        for (var _k = array_length(bots) - 1; _k >= 0; _k--)
        {
            var _b = bots[_k];
            if (_b.state == "closed") { array_delete(bots, _k, 1); continue; }
            _b.think -= _dt * (fast ? 4 : 1);
            if (_b.state != "joined" || _b.think > 0 || _b.layout == undefined || !phonecontroller_player_exists(_b.player)) continue;
            _b.think = 0.25 + random(0.4);
            var _first = (array_length(_b.layout.controls) > 0) ? _b.layout.controls[0].id : "", _d = data(_b.player);
            if (_first == "move" && _d.playing)   // sumo: to the middle, or at somebody
            {
                var _all = playing(), _to = _all[irandom(array_length(_all) - 1)], _tx = data(_to).x, _ty = data(_to).y;
                if (point_distance(0, 0, _d.x, _d.y) > ring * 0.55) { _tx = 0; _ty = 0; }
                var _dir = point_direction(_d.x, _d.y, _tx, _ty) + random_range(-20, 20);
                _b.stick("move", lengthdir_x(1, _dir), lengthdir_y(1, _dir));
                if (random(1) < 0.3) _b.tap("a");
                continue;
            }
            if (_b.did == _b.revision) continue;   // the rest is done once per screen
            _b.did = _b.revision;
            switch (phase)
            {
                case "lobby": if (!_d.ready) _b.tap("ready"); break;
                case "write": if (_d.word == "") _b.write("text", choose("a happy cactus", "the moon", "a fast snail", "breakfast", "a sleepy robot")); break;
                case "cards": if (_d.card == 0 && array_length(_d.hand) > 0) _b.play("hand", [string(_d.hand[irandom(array_length(_d.hand) - 1)])]); break;
                case "vote": if (_d.vote < 0 && array_length(_b.layout.controls) > 1) _b.tap(_b.layout.controls[1 + irandom(array_length(_b.layout.controls) - 2)].id); break;
                case "draw": bot_doodle(_b); break;
            }
        }
    };
    static bot_doodle = function(_b)
    {
        repeat (4)
        {
            var _pts = [], _cx = random_range(0.25, 0.75), _cy = random_range(0.25, 0.75), _r = random_range(0.08, 0.24), _wave = irandom_range(2, 6);
            for (var _a = 0; _a <= 360; _a += 15)
            {
                var _q = _r * (1 + 0.25 * dsin(_a * _wave));
                array_push(_pts, _cx + dcos(_a) * _q, _cy + dsin(_a) * _q);
            }
            _b.draw_stroke("draw", _pts, choose("#1b1e28", "#d63b3b", "#2b6fd6", "#2fa84f", "#e8a21c"), random_range(0.01, 0.03));
        }
        _b.draw_action("draw", "done");
    };

    // ------------------------------------------------------------------------------------------------ every frame
    static step = function()
    {
        var _dt = min(0.05, delta_time / 1000000);
        passed += _dt;
        clock -= _dt;
        step_bots(_dt);
        for (var _k = array_length(sparks) - 1; _k >= 0; _k--)
        {
            var _s = sparks[_k];
            _s.life -= _dt * 2;
            _s.x += _s.vx * _dt;
            _s.y += _s.vy * _dt;
            if (_s.life <= 0) array_delete(sparks, _k, 1);
        }
        if (phase != "lobby" && phonecontroller_player_count() == 0) go("lobby");
        self[$ "step_" + phase](_dt);
    };
    static draw = function()
    {
        draw_clear(UI_BACK);
        self[$ "draw_" + phase]();
        if (phase == "lobby") return;
        // the address stays in the corner: late players can join at any time
        ui_text(1262, 24, phonecontroller_get_short_address() + "   " + phonecontroller_get_code(), 20, UI_DIM, 1);
        var _all = phonecontroller_get_players(), _y = 24;
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            if (phonecontroller_is_connected(_all[_k])) continue;
            ui_text(18, _y, phonecontroller_get_name(_all[_k]) + ": waiting for the phone...", 20, #FFB4A8);
            _y += 26;
        }
    };

    // ------------------------------------------------------------------------------------------------ lobby
    static enter_lobby = function()
    {
        var _all = phonecontroller_get_players();
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            var _d = data(_all[_k]);
            _d.points = 0;
            _d.ready = false;
            _d.playing = false;
            phonecontroller_set_layout(_all[_k], lobby_layout(false), true);
        }
    };
    static step_lobby = function()
    {
        var _all = phonecontroller_get_players(), _ready = 0, _count = 0;
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            var _i = _all[_k], _d = data(_i);
            if (phonecontroller_button_check_pressed(_i, "ready"))
            {
                _d.ready = !_d.ready;
                phonecontroller_set_layout(_i, lobby_layout(_d.ready));
            }
            if (!phonecontroller_is_connected(_i)) continue;
            _count++;
            if (_d.ready) _ready++;
        }
        if (_count < 2 || _ready < _count)
        {
            clock = fast ? 0.5 : 3;
            message = (_count < 2) ? "2 to 8 players" : string(_ready) + " of " + string(_count) + " ready";
            return;
        }
        message = "Starting in " + string(ceil(clock)) + "...";
        if (clock <= 0) go("sumo_intro", 4);
    };
    static draw_lobby = function()
    {
        ui_text(60, 70, "Phone Party", 72);
        ui_text(62, 130, "Your phone is the controller. Nothing to install.", 26, UI_DIM);
        draw_set_font(global.ui_font);
        phonecontroller_draw_qr(60, 180, 340);
        ui_text(430, 210, "1  Use the same Wi-Fi as this TV", 26, UI_TEXT, 0, 340);
        ui_text(430, 262, "2  Scan the square, or open", 26, UI_TEXT, 0, 340);
        ui_text(430, 312, (phonecontroller_get_short_address() == "") ? "(no network)" : phonecontroller_get_short_address(), 36, #FFB27A, 0, 340);
        ui_text(430, 376, "3  Code", 26);
        ui_text(540, 374, phonecontroller_get_code(), 54, #FFB27A);
        ui_text(430, 470, message, 32, UI_ACCENT, 0, 340);
        static _pages = ["1  Ice, 4 phones", "2  Aquarium", "3  64 phones"];
        for (var _i = 0; _i < 3; _i++)
        {
            ui_box(60 + _i * 236, 598, 224, 50, UI_PANEL);
            ui_text(172 + _i * 236, 623, _pages[_i], 22, UI_TEXT, 0.5, 210);
        }
        if (error != 0) ui_text(60, 560, phonecontroller_last_error(), 24, #FF8080);
        ui_text(60, 685, "B: add a bot     T: controller test     Esc: quit", 20, UI_DIM);
        for (var _i = 0; _i < 8; _i++)
        {
            var _y = 50 + _i * 78;
            ui_box(800, _y, 430, 66, UI_PANEL);
            if (!phonecontroller_player_exists(_i)) { ui_text(830, _y + 33, "Player " + string(_i + 1), 24, UI_DIM, 0, 0, 0.5); continue; }
            ui_player(820, _y + 33, _i, 32, 230);
            var _ok = phonecontroller_is_connected(_i), _go = _ok && data(_i).ready;
            ui_text(1210, _y + 33, _go ? "ready" : (_ok ? "..." : "phone lost"), 24, _go ? #58D68D : UI_DIM, 1);
        }
    };

    // ------------------------------------------------------------------------------------------------ 1: sumo
    static enter_sumo_intro = function()
    {
        begin_game();
        var _all = playing(), _n = array_length(_all);
        ring = 270;
        order = [];
        for (var _k = 0; _k < _n; _k++)
        {
            var _d = data(_all[_k]), _l = phonecontroller_layout_gamepad(["DASH"]);
            _d.x = lengthdir_x(180, _k * 360 / _n);
            _d.y = lengthdir_y(180, _k * 360 / _n);
            _d.vx = 0;
            _d.vy = 0;
            _d.alive = true;
            _d.dash = 0;
            _l.title = "Sumo";
            phonecontroller_set_layout(_all[_k], _l);
        }
    };
    static step_sumo_intro = function() { if (clock <= 0) go("sumo", 45); };
    static draw_sumo_intro = function()
    {
        draw_ring();
        ui_text(UI_W / 2, 50, "1  Sumo", 56, UI_TEXT, 0.5);
        ui_text(UI_W / 2, 100, "Push everybody out of the ring. The button dashes.", 28, UI_DIM, 0.5);
    };
    static wrestlers = function() { return array_filter(playing(), function(_i) { return data(_i)[$ "alive"] ?? false; }); };
    static enter_sumo = function() {};
    static step_sumo = function(_dt)
    {
        ring = max(110, 270 - passed * (fast ? 40 : 5));
        var _all = wrestlers(), _n = array_length(_all);
        for (var _k = 0; _k < _n; _k++)
        {
            var _i = _all[_k], _d = data(_i), _sx = phonecontroller_axis_x(_i, "move"), _sy = phonecontroller_axis_y(_i, "move");
            _d.dash = max(0, _d.dash - _dt);
            _d.vx += _sx * 900 * _dt;
            _d.vy += _sy * 900 * _dt;
            if (phonecontroller_button_check_pressed(_i, "a") && _d.dash == 0)
            {
                var _dir = (_sx == 0 && _sy == 0) ? point_direction(_d.x, _d.y, 0, 0) : point_direction(0, 0, _sx, _sy);
                _d.vx += lengthdir_x(420, _dir);
                _d.vy += lengthdir_y(420, _dir);
                _d.dash = 0.8;
            }
            var _slow = power(0.12, _dt);
            _d.vx *= _slow;
            _d.vy *= _slow;
            _d.x += _d.vx * _dt;
            _d.y += _d.vy * _dt;
        }
        for (var _a = 0; _a < _n; _a++)
        {
            for (var _b = _a + 1; _b < _n; _b++)
            {
                var _p = data(_all[_a]), _q = data(_all[_b]), _dist = point_distance(_p.x, _p.y, _q.x, _q.y);
                if (_dist >= 56 || _dist == 0) continue;
                var _nx = (_q.x - _p.x) / _dist, _ny = (_q.y - _p.y) / _dist, _push = (_p.vx - _q.vx) * _nx + (_p.vy - _q.vy) * _ny, _fix = (56 - _dist) / 2;
                _p.x -= _nx * _fix;
                _p.y -= _ny * _fix;
                _q.x += _nx * _fix;
                _q.y += _ny * _fix;
                if (_push <= 0) continue;
                _push = _push * 1.1 + 40;
                _p.vx -= _nx * _push;
                _p.vy -= _ny * _push;
                _q.vx += _nx * _push;
                _q.vy += _ny * _push;
                if (_push < 200) continue;
                phonecontroller_vibrate(_all[_a], 40);
                phonecontroller_vibrate(_all[_b], 40);
                burst((_p.x + _q.x) / 2, (_p.y + _q.y) / 2, 8, c_white);
            }
        }
        for (var _k = 0; _k < _n; _k++)
        {
            var _i = _all[_k], _d = data(_i);
            if (point_distance(0, 0, _d.x, _d.y) < ring + 10) continue;
            _d.alive = false;
            array_push(order, _i);
            phonecontroller_vibrate(_i, [200, 80, 200]);
            wait_screen(_i, "Out!\nLook at the big screen.");
            burst(_d.x, _d.y, 24, phonecontroller_get_color(_i));
        }
        var _left = wrestlers();
        if (array_length(_left) > 1 && clock > 0) return;
        // who stayed longest wins: 3, 2 and 1 points
        for (var _k = 0; _k < array_length(_left); _k++) array_push(order, _left[_k]);
        order = array_filter(order, function(_i) { return phonecontroller_player_exists(_i); });
        var _count = array_length(order);
        for (var _k = 0; _k < min(3, _count); _k++) award(order[_count - 1 - _k], 3 - _k);
        winner = (_count > 0) ? order[_count - 1] : -1;
        go("sumo_end", 4);
    };
    static burst = function(_x, _y, _n, _color) { repeat (_n) array_push(sparks, { x: _x, y: _y, vx: random_range(-260, 260), vy: random_range(-260, 260), life: 1.3, color: _color }); };
    static draw_ring = function()
    {
        var _cx = UI_W / 2, _cy = 405;
        draw_set_circle_precision(64);
        draw_set_color(#2A3350);
        draw_circle(_cx, _cy, ring + 12, false);
        draw_set_color(#E9D8B4);
        draw_circle(_cx, _cy, ring, false);
        draw_set_color(#D8C196);
        draw_circle(_cx, _cy, ring * 0.4, true);
        var _all = wrestlers();
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            var _i = _all[_k], _d = data(_i), _x = _cx + _d.x, _y = _cy + _d.y;
            draw_set_color(c_black);
            draw_set_alpha(0.25);
            draw_circle(_x + 4, _y + 7, 28, false);
            draw_set_alpha(1);
            draw_set_color(phonecontroller_get_color(_i));
            draw_circle(_x, _y, 28, false);
            draw_set_color(c_white);
            if (_d.dash > 0.5) draw_circle(_x, _y, 32, true);
            var _look = (_d.vx == 0 && _d.vy == 0) ? point_direction(_d.x, _d.y, 0, 0) : point_direction(0, 0, _d.vx, _d.vy);
            for (var _e = -1; _e <= 1; _e += 2)
            {
                var _ex = _x + lengthdir_x(15, _look + _e * 28), _ey = _y + lengthdir_y(15, _look + _e * 28);
                draw_set_color(c_white);
                draw_circle(_ex, _ey, 7, false);
                draw_set_color(c_black);
                draw_circle(_ex + lengthdir_x(3, _look), _ey + lengthdir_y(3, _look), 3.5, false);
            }
        }
        for (var _k = 0; _k < array_length(_all); _k++)   // names over everybody, dark: the ring is light
        {
            var _d = data(_all[_k]);
            ui_text(_cx + _d.x, _cy + _d.y - 44, phonecontroller_get_name(_all[_k]), 22, (point_distance(0, 44, _d.x, _d.y) < ring) ? UI_BACK : UI_TEXT, 0.5);
        }
        for (var _k = 0; _k < array_length(sparks); _k++)
        {
            var _s = sparks[_k];
            draw_set_alpha(min(1, _s.life));
            draw_set_color(_s.color);
            draw_circle(_cx + _s.x, _cy + _s.y, 5, false);
        }
        draw_set_alpha(1);
        draw_set_color(c_white);
    };
    static draw_sumo = function() { draw_ring(); ui_text(UI_W / 2, 50, string(ceil(max(0, clock))), 48, UI_TEXT, 0.5); };
    static enter_sumo_end = function()
    {
        var _all = playing();
        for (var _k = 0; _k < array_length(_all); _k++) wait_screen(_all[_k], (_all[_k] == winner) ? "You won!" : "Next game soon...");
    };
    static step_sumo_end = function() { if (clock <= 0) go("cards_intro", 6); };
    static draw_sumo_end = function()
    {
        draw_ring();
        ui_text(UI_W / 2, 60, phonecontroller_get_name(winner) + " wins!", 56, phonecontroller_get_color(winner), 0.5);
        draw_points();
    };

    // ------------------------------------------------------------------------------------------------ 2: lone card
    static enter_cards_intro = function()
    {
        begin_game();
        turn = 0;
        var _all = playing();
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            data(_all[_k]).hand = [1, 2, 3, 4, 5];
            wait_screen(_all[_k], "Next: cards.\nDon't let anybody see your phone!");
        }
    };
    static step_cards_intro = function() { if (clock <= 0) go("cards", 20); };
    static draw_cards_intro = function()
    {
        ui_text(UI_W / 2, 240, "2  Lone card", 64, UI_TEXT, 0.5);
        ui_text(UI_W / 2, 330, "Play a card in secret. The highest number that nobody else played", 30, UI_DIM, 0.5);
        ui_text(UI_W / 2, 375, "wins that many points. Three turns, and each card only once.", 30, UI_DIM, 0.5);
    };
    static enter_cards = function()
    {
        static _colors = [ #8FD3FF, #A9E5A0, #FFE08A, #FFB27A, #FF9AA8];
        turn++;
        var _all = playing();
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            var _d = data(_all[_k]), _cards = [];
            _d.card = 0;
            for (var _c = 0; _c < array_length(_d.hand); _c++) array_push(_cards, { id: string(_d.hand[_c]), text: string(_d.hand[_c]), note: "points", color: _colors[_d.hand[_c] - 1] });
            phonecontroller_set_layout(_all[_k], phonecontroller_layout_hand(_cards, "Turn " + string(turn) + " of 3: play one in secret"));
        }
    };
    static play_card = function(_i, _card)
    {
        var _d = data(_i);
        _d.card = _card;
        array_delete(_d.hand, array_get_index(_d.hand, _card), 1);
        wait_screen(_i, "You played " + string(_card) + ".\nShh...");
    };
    static step_cards = function()
    {
        if (clock > 0 && !all_done(function(_d) { return _d.card > 0; })) return;
        var _all = playing(), _count = array_create(6, 0);
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            if (data(_all[_k]).card == 0) play_card(_all[_k], data(_all[_k]).hand[0]);   // too slow: the lowest one
            _count[data(_all[_k]).card]++;
        }
        winner = -1;
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            var _c = data(_all[_k]).card;
            if (_count[_c] == 1 && (winner < 0 || _c > data(winner).card)) winner = _all[_k];
        }
        if (winner >= 0)
        {
            award(winner, data(winner).card);
            phonecontroller_vibrate(winner, [80, 60, 80]);
        }
        go("cards_end", 6);
    };
    static draw_table = function(_open)
    {
        var _all = playing(), _n = array_length(_all), _w = 1160 / max(4, _n);
        for (var _k = 0; _k < _n; _k++)
        {
            var _i = _all[_k], _card = data(_i).card, _x = UI_W / 2 + (_k - (_n - 1) / 2) * _w, _on = _open && _i == winner, _y = _on ? 240 : 270;
            ui_box(_x - 55, _y, 110, 160, (_card == 0) ? UI_PANEL : (_open ? c_white : phonecontroller_get_color(_i)));
            if (_card > 0) ui_text(_x, _y + 80, _open ? string(_card) : "?", 72, _open ? (_on ? #D64545 : UI_BACK) : UI_TEXT, 0.5);
            ui_text(_x, 470, phonecontroller_get_name(_i), 26, phonecontroller_get_color(_i), 0.5, _w - 12);
        }
    };
    static draw_cards = function()
    {
        ui_text(UI_W / 2, 90, "Turn " + string(turn) + " of 3", 56, UI_TEXT, 0.5);
        ui_text(UI_W / 2, 160, string(ceil(max(0, clock))), 40, UI_DIM, 0.5);
        draw_table(false);
    };
    static enter_cards_end = function() {};
    static step_cards_end = function()
    {
        if (clock > 0) return;
        if (turn < 3) go("cards", 20);
        else go("write", 45);
    };
    static draw_cards_end = function()
    {
        if (winner < 0 || !phonecontroller_player_exists(winner)) ui_text(UI_W / 2, 110, "Nobody was alone. No points!", 52, UI_DIM, 0.5);
        else ui_text(UI_W / 2, 110, phonecontroller_get_name(winner) + " wins " + string(data(winner).card) + ((data(winner).card == 1) ? " point!" : " points!"), 52, phonecontroller_get_color(winner), 0.5, 1200);
        draw_table(true);
        draw_points();
    };

    // ------------------------------------------------------------------------------------------------ 3: doodle
    static enter_write = function()
    {
        begin_game();
        var _all = playing();
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            var _d = data(_all[_k]);
            _d.word = "";
            _d.task = "";
            _d.finished = false;
            _d.drawing = undefined;
            _d.vote = -1;
            _d.votes = 0;
            phonecontroller_set_layout(_all[_k], phonecontroller_layout_text("Write something for a friend to draw", 24), true);
        }
    };
    static step_write = function()
    {
        if (clock > 0 && !all_done(function(_d) { return _d.word != ""; })) return;
        // each word goes to the next player
        var _all = playing(), _n = array_length(_all);
        for (var _k = 0; _k < _n; _k++)
        {
            var _word = data(_all[_k]).word;
            data(_all[(_k + 1) mod _n]).task = (_word == "") ? "a friendly monster" : _word;
        }
        go("draw", 60);
    };
    static draw_write = function()
    {
        ui_text(UI_W / 2, 180, "3  Doodle", 64, UI_TEXT, 0.5);
        ui_text(UI_W / 2, 270, "Write something on your phone for a friend to draw", 32, UI_DIM, 0.5);
        ui_text(UI_W / 2, 350, string(ceil(max(0, clock))), 48, UI_TEXT, 0.5);
        var _all = playing(), _n = array_length(_all);
        for (var _k = 0; _k < _n; _k++)
        {
            var _x = UI_W / 2 + (_k - (_n - 1) / 2) * 145, _done = data(_all[_k]).word != "";
            ui_box(_x - 66, 450, 132, 90, _done ? #22553A : UI_PANEL);
            ui_text(_x, 480, phonecontroller_get_name(_all[_k]), 22, phonecontroller_get_color(_all[_k]), 0.5, 120);
            ui_text(_x, 515, _done ? "done" : "...", 22, UI_TEXT, 0.5);
        }
    };
    static enter_draw = function()
    {
        var _all = playing();
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            phonecontroller_set_layout(_all[_k], phonecontroller_layout_drawing("Draw: " + data(_all[_k]).task), true);
            data(_all[_k]).drawing = phonecontroller_get_drawing(_all[_k], "draw");   // it fills up while they draw
        }
    };
    static step_draw = function() { if (clock <= 0 || all_done(function(_d) { return _d.finished; })) go("vote", 30); };
    static draw_draw = function()
    {
        ui_text(UI_W / 2, 45, "Draw!  " + string(ceil(max(0, clock))), 44, UI_TEXT, 0.5);
        draw_gallery();
    };
    static draw_gallery = function()
    {
        var _all = playing(), _n = array_length(_all), _rows = (_n <= 4) ? 1 : 2, _cols = ceil(_n / _rows), _size = min(1200 / max(1, _cols) - 20, 590 / _rows - 50);
        for (var _k = 0; _k < _n; _k++)
        {
            var _i = _all[_k], _d = data(_i), _x = UI_W / 2 + ((_k mod _cols) - (_cols - 1) / 2) * (_size + 20) - _size / 2, _y = 90 + (_k div _cols) * (_size + 54);
            draw_set_color(c_white);
            draw_rectangle(_x, _y, _x + _size, _y + _size, false);
            phonecontroller_draw_drawing(_d.drawing, _x, _y, _size, _size);
            // whose drawing it is stays a secret until the votes are in
            if (phase == "vote") ui_text(_x + _size / 2, _y + _size + 24, _d.task, 24, UI_TEXT, 0.5, _size);
            else ui_text(_x + _size / 2, _y + _size + 24, phonecontroller_get_name(_i), 24, phonecontroller_get_color(_i), 0.5, _size);
            if (phase != "vote_end" || _d.votes == 0) continue;
            ui_box(_x + _size - 70, _y + 8, 62, 44, #D64545);
            ui_text(_x + _size - 39, _y + 30, "+" + string(_d.votes * 2), 28, c_white, 0.5);
        }
    };
    static enter_vote = function()
    {
        var _all = playing();
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            var _controls = [{ type: "label", id: "question", text: "Which drawing is the best?", x: 4, y: 1, w: 92, h: 14 }], _n = 0;
            for (var _j = 0; _j < array_length(_all); _j++)
            {
                if (_j == _k) continue;   // not your own
                array_push(_controls, { type: "button", id: "vote" + string(_all[_j]), text: data(_all[_j]).task, x: 6, y: 17 + _n * 11.6, w: 88, h: 10 });
                _n++;
            }
            phonecontroller_set_layout(_all[_k], { orientation: "portrait", controls: _controls });
        }
    };
    static step_vote = function()
    {
        var _all = playing(), _n = array_length(_all);
        for (var _k = 0; _k < _n; _k++)
        {
            var _d = data(_all[_k]);
            for (var _j = 0; _j < _n && _d.vote < 0; _j++)
            {
                if (_j == _k || !phonecontroller_button_check_pressed(_all[_k], "vote" + string(_all[_j]))) continue;
                _d.vote = _all[_j];
                data(_all[_j]).votes++;
                wait_screen(_all[_k], "Voted!");
            }
        }
        if (clock > 0 && _n > 1 && !all_done(function(_d) { return _d.vote >= 0; })) return;
        for (var _k = 0; _k < _n; _k++) if (data(_all[_k]).votes > 0) award(_all[_k], data(_all[_k]).votes * 2);
        go("vote_end", 7);
    };
    static draw_vote = function()
    {
        ui_text(UI_W / 2, 45, "Vote on your phone  " + string(ceil(max(0, clock))), 44, UI_TEXT, 0.5);
        draw_gallery();
    };
    static enter_vote_end = function() {};
    static step_vote_end = function() { if (clock <= 0) go("podium", 60); };
    static draw_vote_end = function()
    {
        ui_text(UI_W / 2, 45, "Two points for every vote", 44, UI_TEXT, 0.5);
        draw_gallery();
    };

    // ------------------------------------------------------------------------------------------------ the end
    static ranking = function()
    {
        var _all = phonecontroller_get_players();
        array_sort(_all, function(_a, _b) { return data(_b).points - data(_a).points; });
        return _all;
    };
    static enter_podium = function()
    {
        var _all = ranking();
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            phonecontroller_set_layout(_all[_k], { controls: [
                { type: "label", id: "place", text: (_k == 0) ? "You win the party!" : "Place " + string(_k + 1), x: 5, y: 5, w: 90, h: 35 },
                { type: "button", id: "again", text: "PLAY AGAIN", color: "player", x: 10, y: 45, w: 80, h: 45 }] });
        }
        if (array_length(_all) > 0) phonecontroller_vibrate(_all[0], [100, 50, 100, 50, 300]);
    };
    static step_podium = function() { if (clock <= 0 || phonecontroller_button_check_pressed(PHONECONTROLLER_ALL, "again")) go("lobby"); };
    static draw_podium = function()
    {
        var _all = ranking();
        if (array_length(_all) > 0) ui_text(UI_W / 2, 80, phonecontroller_get_name(_all[0]) + " wins the party!", 64, UI_TEXT, 0.5, 1000);
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            var _y = 160 + _k * 64;
            ui_box(340, _y, 600, 56, (_k == 0) ? #5A4412 : UI_PANEL);
            ui_text(365, _y + 28, string(_k + 1), 30, UI_DIM);
            ui_player(400, _y + 28, _all[_k], 32, 380);
            ui_text(915, _y + 28, string(data(_all[_k]).points), 34, UI_TEXT, 1);
        }
    };
    /// Everybody's points along the bottom, with what this game gave
    static draw_points = function()
    {
        var _all = ranking();
        for (var _k = 0; _k < array_length(_all); _k++)
        {
            var _d = data(_all[_k]), _x = 20 + _k * 155;
            ui_box(_x, 660, 146, 46, UI_PANEL, 12);
            ui_text(_x + 10, 683, phonecontroller_get_name(_all[_k]), 20, phonecontroller_get_color(_all[_k]), 0, 72);
            ui_text(_x + 138, 683, string(_d.points) + ((_d.gain > 0) ? " +" + string(_d.gain) : ""), 20, UI_TEXT, 1);
        }
    };

    error = phonecontroller_start({ game_name: "Phone Party", max_players: 8, accent: #FF7A2F, on_join: joined, on_text: wrote, on_cards: played, on_drawing: drew });
    go("lobby");
}
