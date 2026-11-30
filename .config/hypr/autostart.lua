-- Extra autostart processes

-- set hyprcursor theme
o.exec_on_start("hyprctl setcursor Bibata-Modern-Classic 24")
local home = os.getenv("HOME")
o.exec_on_start(home .. "/bin/launch-tick-tick-on-mini-monitor")
o.exec_on_start(home .. "/bin/random-wallpaper")
