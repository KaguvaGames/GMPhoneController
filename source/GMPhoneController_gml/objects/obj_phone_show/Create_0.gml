// One of the three pages with phones in front of a big screen: see scr_phone_show
var _clip = phone_show_wanted();
show = new PhoneShow(global.phone_show, _clip != "" ? new PwReel(_clip) : undefined);
