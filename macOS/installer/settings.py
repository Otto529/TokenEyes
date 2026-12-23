# From the project root after sh macOS/build.sh: dmgbuild -s macOS/installer/settings.py TokenEyes TokenEyes.dmg
files = ["TokenEyes.app"]
symlinks = {"Applications": "/Applications"}
icon = "macOS/TokenEyes.icns"
background = "macOS/installer/install.png"
window_rect = ((200, 160), (660, 388))
icon_locations = {"TokenEyes.app": (158, 203), "Applications": (502, 203)}
icon_size = 116
text_size = 14
