// Opens the demo, or runs the autotest (GMPHONE_AUTOTEST=1 or -phone_autotest: see scr_phone_autotest)
ui_start();

// The QR code comes from the GMQRCode scripts (a separate extension). Any other maker works: give it the address, get a
// square array of rows, true = dark, or a sprite. Without this line phonecontroller_draw_qr shows the address as text.
phonecontroller_set_qr(phone_make_qr);

test = phone_autotest_wanted() ? new PhoneAutotest() : undefined;
global.phone_show = 0;
if (test == undefined && phone_show_wanted() != "") phone_show_open(phone_show_page(phone_show_wanted()));
else if (test == undefined) room_goto((environment_get_variable("GMPHONE_SERVE") == "1") ? rm_phone_tester : rm_phone_party);
