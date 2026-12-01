import os.path

application = defines["app"]
app_name = os.path.basename(application)

format = "ULFO"
filesystem = "HFS+"

files = [application]
symlinks = {"Applications": "/Applications"}

icon = os.path.join(application, "Contents", "Resources", "AppIcon.icns")
background = os.path.join(defines["settings_dir"], "background.png")

window_rect = ((200, 160), (640, 428))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
icon_size = 112
text_size = 13
icon_locations = {
    app_name: (160, 200),
    "Applications": (480, 200),
    ".background.tiff": (1200, 1200),
    ".VolumeIcon.icns": (1320, 1200),
}
