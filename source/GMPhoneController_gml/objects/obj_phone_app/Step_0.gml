if (test != undefined) { test.step(); return; }
if (keyboard_check_pressed(vk_escape)) game_end();
if (keyboard_check_pressed(ord("T"))) room_goto((room == rm_phone_tester) ? rm_phone_party : rm_phone_tester);
if (keyboard_check_pressed(vk_f11)) window_set_fullscreen(!window_get_fullscreen());
