# Dream

Your own desktop, on Hyprland. At rest there is only the time at the top of the
screen; everything else grows out of it when you ask for it. It is
the desktop the installer in this repo brings, and the only one.

## Up to date

`rebuild --only 25-shell` brings it up to date with the repo. Your own things in
`~/.config/dream` stay as they are.

## The first keys

| Key | |
|---|---|
| `Super A` | find and start anything |
| `Super /` | every key, also in Settings, Keys |
| rest on the time | the week, and your workspaces |
| click the time | sound, network, VPN, what is playing, what is waiting |
| right click on the time | Settings |
| three fingers down, up, sideways | Home, the launcher, the next workspace |

## Make it yours

Nearly everything has a switch in Settings, and every switch is a line in one
file. What you make yourself lives in `~/.config/dream`, and no update touches it.

| Yours | Holds |
|---|---|
| `settings.json` | only what you changed; saving it by hand works at once |
| `looks.json` | your own themes |
| `wallpapers/` | your pictures, a folder for each theme; a picture dropped in loose is sorted by its colours |
| `hypr/*.lua` | anything Hyprland can do, read after the desktop's own rules |
| `tiles/` `island/` `side/` | your own switches in Home, views of the island, pieces beside it |

`dream new tile NAME` makes an example to change; so do `dream new view`,
`dream new piece` and `dream new look`. A saved change shows at once. `dream`
alone lists everything it can do.

## Folded over

A laptop that folds turns its picture, touch and pen with it. Home then has a
switch, Turning, that holds the picture as it is. `dream check` says whether the
motion sensor and the hinge answer.

## Used from the laptop

`remote away` on the PC, or `pc` on the laptop, locks Dream and shows it there.
Only the streamed screen is on then, and only the laptop's keys count. `remote off`
brings the PC's own screens and keyboards back; so do a press on its power button and
leaving it alone for 12 minutes.

## In this folder

| Folder | What is in it |
|---|---|
| `login/` | the login screen; its colours are in `theme.conf` |
| `shell/` | what you see, drawn by Quickshell |
| `shell/core/` | what it knows: settings, look, sound, network, windows, one file each |
| `shell/island/` | the island, and one file for each view of it |
| `shell/home/`, `tiles/` | the pages and switches in Home |
| `shell/settings/` | the Settings window; its list of rows is `Catalog.qml` |
| `shell/sky/`, `data/stars.json` | the theme Constellations: its real stars, and what each figure opens |
| `shell/parts/` | buttons, lists, sliders and the like, used everywhere |
| `shell/panels/`, `side/` | the wallpaper, and the strips beside the island |
| `hypr/` | windows, keys, screens, start: `hyprland.lua` reads `parts/` |
| `keys.json` | every key, read by Hyprland and by Settings |
| `wallpapers/` | the pictures, and the scripts that paint them |
| `session/` | what makes it a desktop of its own on the login screen |
| `bin/` | `dream`, its command, and its helpers |

`tests/dream.bats` checks all that can be checked without a screen.
