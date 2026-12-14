var _turn = keyboard_check_pressed(vk_right) - keyboard_check_pressed(vk_left);
if (_turn != 0) show_page(page + _turn);
if (keyboard_check_pressed(ord("V"))) phonecontroller_vibrate(PHONECONTROLLER_ALL, [100, 50, 100]);
if (keyboard_check_pressed(ord("M")))
{
    phonecontroller_show_message(PHONECONTROLLER_ALL, "Hello from the game");
    phonecontroller_send(PHONECONTROLLER_ALL, "say", "Hello from the game");
}
if (!serving) return;
// how often each control was pressed, for tools/web/test_page.mjs
var _all = phonecontroller_get_players();
for (var _k = 0; _k < array_length(_all); _k++)
{
    var _layout = phonecontroller_get_player(_all[_k]).layout;
    for (var _c = 0; _layout != undefined && _c < array_length(_layout.controls); _c++)
    {
        var _id = _layout.controls[_c].id;
        if (phonecontroller_button_check_pressed(_all[_k], _id)) struct_set(presses, _id, (struct_exists(presses, _id) ? struct_get(presses, _id) : 0) + 1);
    }
}
