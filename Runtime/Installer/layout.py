import os

app = os.path.abspath(defines["app"])
files = [app]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(app, "Contents/Resources/Cricket.icns")
background = os.path.abspath(defines["background"])
window_rect = ((260, 180), (680, 420))
icon_locations = {"Cricket.app": (162, 212), "Applications": (518, 212)}
icon_size = 106
text_size = 13
