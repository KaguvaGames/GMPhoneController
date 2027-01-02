if (test != undefined) { test.step(); return; }
if (keyboard_check_pressed(vk_escape)) { if (room == rm_phone_show && phone_show_wanted() == "") room_goto(rm_phone_party); else game_end(); }
for (var _i = 0; _i < 3; _i++) if (keyboard_check_pressed(ord("1") + _i)) phone_show_open(_i);
if (keyboard_check_pressed(ord("T"))) room_goto((room == rm_phone_tester) ? rm_phone_party : rm_phone_tester);
if (keyboard_check_pressed(vk_f11)) window_set_fullscreen(!window_get_fullscreen());
