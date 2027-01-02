if (keyboard_check_pressed(ord("B"))) party.add_bot();
if (party.phase == "lobby" && mouse_check_button_pressed(mb_left) && device_mouse_y_to_gui(0) > 596 && device_mouse_y_to_gui(0) < 650)
{
    // the three pages with pretend phones
    var _nr = floor((device_mouse_x_to_gui(0) - 60) / 236);
    if (_nr >= 0 && _nr < 3) { phone_show_open(_nr); return; }
}
party.step();
