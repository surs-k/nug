# Changelog

What changed, newest first, in the form of [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). A git tag marks the end of each slice of the plan; the first, `slice-2`, holds everything from 16 November 2026 to the end of slice 2.


## Unreleased

Slice 4, Internet, remote and local AI, is next. It becomes `slice-4` when slice 4 ends.

### Added

- Super Tab, or Super Shift Tab, on the laptop goes to the PC at home and back, like a workspace of its own. Its picture stays open meanwhile; not there yet, the key brings it. It is the one key the picture does not take. The island shows a small mark while the PC is open and out of sight.
- Leaving the PC at home asks whether to shut it down, not whether it may sleep. Enter keeps it on, locked. `pc sleep` still puts it to sleep.
- The pen of a drawing tablet looks around in games. A game that turns the view, and the PC's picture on the laptop, hear only how far a mouse moved, and a pen tells where it is. While a window holds the pointer, the pen is a mouse: tip and upper button left, lower button right; everywhere else it stays a pen. A click keeps the view still: how far the pen may slip meanwhile is a setting too. Settings, Mouse and keyboard, Drawing tablet, has both.
- The Bluetooth page shows the code of a phone or a keyboard, and takes one, and says why a device did not connect.
- Headphones such as AirPods get their sound: the page asks for it after pairing. Before, they were paired, nobody asked, and they hung up again.
- Any shortcut can be a button of the mouse: back, forward, and the twelve at the side of a Naga and its like, without another program. A button can also send other keys, such as Ctrl C.
- Constellations wears a new sky, Deep sky, with a second one beside it, Clear night. Every wallpaper can be removed, also those that came with Dream: the file goes, an update leaves it away, and Settings, Look, brings it back.
- "Try the looks", in the launcher and in Settings: twelve choices, one at a time on your own desktop, with a button that shows each one at work. Three kinds of stars, three lines to link them with, how a window opens after a figure, whether a message comes as a shooting star, how see-through windows are, corners and gaps, the time, movement, icons, the lock screen.
- After you link a figure, four of its stars fly to the corners of the window it opens, in 150 milliseconds; the window never waits for them. A message lets a star fall, then the island opens.
- One window alone stands with softer corners and more room, from six on they stand closer. Hyprland counts them by itself.
- How see-through a window is while you are in it, for each program: solid, dark glass or clear, with Super+C. The terminal ships clear. The windows you are not in show the wallpaper sharp behind them.
- The lock screen shows the picture sharp, with the stars you link where they stand, and a star for each letter you type.
- The time stands alone at the top edge, without the pill behind it, and a little higher. Settings, The island, "Its shape", has the pill, and one that grows out of the edge.
- A dark picture you add while you wear Constellations stays with it, and any picture can be moved there from its menu.
- Dream shows how busy the computer is in percent: processor, memory, graphics card and its memory. Settings, The island, "How busy the computer is" puts them beside the time, always or while something works hard, and you pick which ones. The Computer view has them too, for each program as well; a small switch there changes between percent and GB, and a pin keeps the percentages beside the time. Nothing is measured while the screen is locked.
- A laptop that folds over: the picture, touch and the pen turn with it, by its motion sensor, or by the hinge alone where there is none. Home shows a switch, Turning, only while it is folded or turned: "Stays this way" holds the picture for reading in bed. Settings, Screens switches it off. `dream check` says what the laptop tells about itself. Proven with a pretend folding laptop in the VM; the real one is yours to try.
- Dream on a touchpad: three fingers down open Home, up the launcher, sideways the next workspace, and closing goes the same way back. Two fingers apart zoom the picture. On a touch screen one finger from the left or right edge brings the next workspace.
- Brightness by the clock, in Dream itself: Settings, Screens, "Follows the day", with a level for noon and one for night, and each monitor a little brighter or darker beside the others. A change by hand fades back into it over three hours. A monitor that is still waking up is asked again until it answers, also when none answered because the PC was falling asleep right then. On a laptop it is off until you switch it on, and its night begins at 35 %, since such a screen is nearly black long before zero.
- Dream says when your Mullvad time runs out, from three days before. It asks for the day only; your account's number stays where it is.
- The Pi's card can be written on the laptop, in its own card reader. There `pi.sh` asks the PC for its network card and its key over the road `pc setup` made, so the Pi obeys the PC and lets the laptop only wake it, as when the card is written on the PC.
- `rebuild --only` takes several stages at once, and `rebuild-update` names everything that changed as one command, without the stages this machine left out.
- Starting the PC from away: `pc` on the laptop, also in the launcher as PC at home. The Pi wakes the PC; a PC that started from off asks its disk's question on the laptop, and you type your PIN there; then the PC locks and its screen comes to the laptop, while its own screens stay dark and its own keyboards are off. `pc shell` is a terminal there, also when Tailscale on the PC is what broke; `pc sleep`, `pc restart` and `pc off` do what they say. Off until you ask for it: `rebuild --only 36-away`, on the laptop first, then on the PC with the laptop's key on a stick. Proven between two test VMs on 25 December 2026 with Secure Boot, the seal and a virtual chip: from asleep, from off, after a restart, wrong PINs, and a chip that locked itself (the spare passphrase opens it from away too). Not yet on the PC's own board and NVIDIA card, nor with a real Pi.
- `pc setup` on the laptop learns the PC and the Pi, and pairs Moonlight with the PC by itself: no page of Sunshine's to open, no digits to carry over, no password for it. Proven with the real Moonlight and Sunshine between two test VMs.
- `remote forget`, for a lost laptop: takes every laptop's key out of the PC, its start files, Sunshine and the Pi.
- With the same stage, a PC that crashes or hangs starts again by itself and waits at your PIN: after a kernel crash in 10 seconds, and by the board's own watchdog 3 to 6 minutes after the system went silent.
- The key of the door for the PIN is tried at each start. When the chip no longer opens it, as after a repair from the stick, the start files are made again by themselves, and `rebuild verify` says how it stands.
- A chip that was emptied or changed also shut the VMs out: libvirt could not open its own key any more. Pairing the chip again now gives it a new one.
- Security, what that opens: while the disk waits for its PIN, port 2222 answers your laptop's key and can do nothing but take the PIN. It has no way out of your home, and is gone once the disk is open. On the network cable, the PC's own SSH answers devices at home, keys only; before, only your tailnet.
- `remote away`: as `remote on`, for a PC nobody sits at. It locks first and shows nothing if it can't, locks again a minute after the laptop is gone, and undoes everything after 12. A stream that shows only the lock counts as gone. A press on the PC's power button, or putting it to sleep, gives its screens and keyboards back at once. If the lock ever fails to come, the screens stay dark. Bluetooth keyboards and ones plugged in later are off too.
- With an NVIDIA card, Sunshine is told to use that card, so it can't slip to the Intel chip.
- The drawing tablet XP-Pen Deco 01 V3 works as soon as it is plugged in, with what Linux itself brings: no driver of its maker, no extra program. Pressure, tilt, both pen buttons and the eraser work in Krita; a circle stays a circle on any screen; its eight keys mean the same on Colemak. Settings, Mouse and keyboard, shows a field to try the pen while a tablet is plugged in. In a program that knows no pens, such as the terminal, a tap does nothing. `rebuild --only 25-shell` brings it, then plug the tablet in.
- `VM_USB_DISK=FILE` plugs a disk image into the test VM as a USB drive; the outside copy is tested with it.
- A throwaway computer: `throwaway`, or Throwaway computer in the launcher. Fedora's live system in a window, with no disk; it reaches the internet but nothing in your home. What lies in `~/Throwaway` goes in on a read-only disc. Close the window and all of it is gone. PC only.
- The install stick has a fifth choice, repair, for a machine that no longer starts: it asks the spare passphrase and makes kernels, start files and start menu again. It erases nothing and leaves your files shut. Restart is now the sixth.
- `remote game`: for a game in a VM. The VM's screen goes to 1280x720, which streams at 60 pictures a second; 1080p gave about 38, because a VM's processor has to pack every picture. `remote off` gives the size back. On the PC it is the same as `remote on`.
- A monthly backup test: 200 files are read back from the copy and compared with the snapshot of the same moment. A test that fails, or is over 45 days old, says so.
- Programs from the AUR are built from the recipe commit in `configs/aur.conf`; a name without one is refused. Updates still go through `yay`, which asks you.
- The report lists the versions of what matters most, and writes all of them to `rebuild-report-packages.txt`, so two machines can be compared.
- Dream wears the Bibata pointer, the one HyDE uses, on the login screen as well.
- Tests that notice when a stage loses one of its parts, when a check looks for something nothing makes, and when an update forgets which stage to run again.

- `remote on` also opens Sunshine's door to your own devices on the tailnet, and only there; `remote off`, or a shutdown, closes it. At home without the tailnet, Gufw's switch does that as before.
- Security: what you host (search, Odysseus, ComfyUI, Docker's containers) reaches the internet but no device in your home or on your tailnet. A container could reach all of them before. Name lookups still work.
- Security: nothing goes out at start before Mullvad's firewall is up; Mullvad's own start blocker is on. Should Mullvad's service ever not start, there is no internet until it does.
- Security: Mullvad takes orders from your account only. The services' account could switch the VPN off before.
- Security: `su` works for your account only and counts wrong tries. The services' account could try your PIN without end before.
- Security: three kernel settings and four unused network protocols, from the system audit (Lynis 3.1.7).
- The Raspberry Pi that wakes the PC, in `pi/`. `bash ~/rebuild/scripts/pi.sh write FOLDER` fills in a Raspberry Pi OS Lite card; it asks for the Wi-Fi, your public keys and the PC's network card, and the answers go onto the card only. `ssh pi wake` wakes the sleeping PC and says when it is on. Keys only, a laptop key that can do nothing but wake, updates by themselves, a firewall that lets in SSH from home and your Tailscale devices only, and Tailscale waiting for you to join it. The steps of the day are in `pi/README.md`. Proven on a stand-in in the test VM on 23 December 2026, not yet on a real Pi.
- The PC's network card can be woken over the network, from its next start. Not on the laptop.
- ComfyUI under an account of its own, `comfyui`, by its own installer, comfy-cli, instead of Docker. It opens with `comfyui`, from the launcher, or with Super+Shift+C; LibreWolf opens once it is ready, and Ctrl+C in its window, or closing it, stops it. Custom nodes reach ComfyUI's own files and nothing of yours. Models, input, output and workflows are in `/home/ai/comfyui`, yours to use like any folder. Proven in the test VM on the processor, not yet on an NVIDIA card.
- ComfyUI keeps itself up to date: when you open it and its last update is over a week old, the version you have is set aside and it updates first; if the new one will not install or start, the old one comes back by itself. ComfyUI: previous version in the launcher goes back later. Nothing runs at night.
- `backup`: your copies in one command. `backup` says how old each one is, `backup now` makes one, also as Back up now in the launcher and without the admin password, `backup check` compares 20 files, and `backup drive` sets up a USB drive that renews itself: plug it in, wait for the message, unplug it. That drive is locked, opens on any Linux computer with its passphrase, keeps 4 weeks and 6 months, and is asked for after 30 days.
- The nightly copy takes the whole system disk too, and the services' data. One system point stays on the SSD, which the next copy builds on.
- A copy that does not finish says so: a message in your session, once, also the next morning, and a line in the health check and the report. In October 2026, 21 nights in a row ended half done and nothing told you.
- What search and Odysseus keep has an area of its own on the data disk, `@services`: a reinstall that keeps your files keeps your chats, and going back to an older system leaves them alone. Data from an earlier install moves over by itself, and gets the account's new numbers after a reinstall.
- The copies are places in Dolphin: Earlier versions and Backup drive. The drive stays asleep until you click it.
- Dream, your own desktop, in `dream/`: one island in the middle of the top edge that shows the time and grows into the week, the calendar, Home, the launcher, notifications, sound and everything else; four themes, one of them a night sky whose constellations open things when you link their stars; pictures that sort themselves into themes by colour; a performance view with your internet speed and a way to quit programs; its own lock screen, login screen and Settings. Every change of yours lives in `~/.config/dream`, which an update never touches. `rebuild --only 25-shell` brings it up to date. Guide: `dream/README.md`. Proven in the test VM only, not yet on an NVIDIA card or two screens.
- `rehearse.sh`: install day tried first in a VM that holds a copy of this PC's own files, with disks of the same kind, size and name. `outside.sh`: a copy of your files on a drive you unplug, without VMs, Steam's games or earlier versions.
- The laptop can stream a PC VM until the PC's install day: `dream-vm.sh stream on` asks QEMU to pass Sunshine's six streaming ports from the PC's address at home into the running VM, started from virt-manager or a window, and `stream off` takes them away; switching the VM off ends it too. Only the home address, since Tailscale lets its own network past the firewall. Every port is checked before any is passed, and it prints the lines for the PC's own firewall. Proven between two test VMs on 21 December 2026: Moonlight in one paired with Sunshine in the other, through the PC, and showed its screen.
- Moonlight on the laptop reaches the PC without a question: an OpenSnitch rule, first in line, holds it to Sunshine's ports and to addresses at home or on a tailnet, and a second rule refuses anything else it tries. Unanswered, its look-up of the home's outside address had been a no that covered the whole program until the next restart.
- `VM_HEADLESS_GL=1` gives a test VM with no window the 3D card virt-manager gives the everyday VMs, which Sunshine needs to see the VM's screen.
- An install stick with these scripts inside, so nothing waits on GitHub: `bash ~/rebuild/scripts/stick.sh build` makes it in a throwaway VM from Arch's own recipe, after the Arch ISO's signature checks out against Arch's keys; `stick.sh write` puts it on a USB stick, offering only a removable USB disk of 256 GB or less with nothing mounted, and reads it back. It starts in Colemak with a menu: check (what the machine has, changing nothing), Wi-Fi (the password goes into iwd's own file, never onto a command line), install, shell, restart. It carries Broadcom's Wi-Fi driver, which left Arch's ISO after August. On a USB start it copies itself into memory and can be pulled out.
- `vm-test.sh run --stick FILE`: the test starts from the stick through the VM's firmware, as a USB disk, and pulls the stick out once it has copied itself in.
- `sudo backup-check` on the PC, also `sudo bash ~/rebuild/scripts/backup-check.sh` on today's PC: 20 files that have not changed since the newest home copy on the backup drive are compared with that copy, and it says ok, or how many differ or are missing, never which.
- The stash also copies today's whole system onto the backup drive, read-only, as `/mnt/backup/old-system-DATE`, so what the stash leaves out can still be found after the reinstall. One copy is kept; the older one goes once the new one is whole.
- Idle, Claude's defaults, taken 21 December: the screen locks after 10 idle minutes and switches off at 11, and neither machine sleeps by itself; sleeping by hand still works and wakes to the lock screen. The laptop's lid locks it. The numbers are in `~/.config/hypr/hypridle.conf`, which a rerun leaves alone; HyDE's old file is kept beside it.
- The laptop install, for any laptop: Sound Open Firmware, which many Intel laptops since about 2019 need for any sound, and Marvell's Wi-Fi firmware; a Broadcom card gets its driver for both kernels. Hyprland picks the laptop screen's scale. A laptop whose firmware refuses a new start entry still installs, and starts from the fallback copy.
- No VMs and no games on the laptop, your call, 21 December: no virt-manager, Steam, gamescope, Prism Launcher or 32-bit parts, and its disk holds your home only, without areas for games, VMs, Docker and AI models. A laptop installed earlier loses them at its next `rebuild --only 40-virt` and `60-uprefs`; QEMU stays, since Claude Desktop needs it.
- LibreWolf lost its key, Super+L, which also locked the screen (it has it back since 25 December, and locking has no key). You said LibreWolf was for local hosting, so it stays on the PC for Odysseus and ComfyUI, which open it themselves. The laptop install never had it.
- The laptop's own install, your call: the installer asks "Is this the laptop", guessing yes when it finds a battery. One external SSD holds three parts, the start area, the system (a quarter of the SSD, 64 to 160 GiB) and your files, each part locked as the PC's two disks are, so every stage and the keep-your-files reinstall work the same. The drivers for every USB disk and keyboard go into the start file, so another port or dock still starts it, and it gets both makers' microcode. Nothing is hosted on it: no services, local AI, Sunshine, second browser or SSH logins; it gets Moonlight and Tailscale instead. `MACHINE=laptop` in the answers; `vm-test.sh run --laptop` tests it on a USB disk.
- Odysseus, the AI workspace, with llama.cpp running your own models, under search's account, selfhost, and only while you use it: opening http://127.0.0.1:7000, or typing `odysseus`, starts it, and it stops 15 minutes after your last visit. llama.cpp empties the graphics card after 5 idle minutes, and `odysseus stop` empties it at once. Models are `.gguf` files you drop in `/home/ai/models`; `settings.ini` there holds a model's own settings. Odysseus is pinned to the version tried on the real PC, 1.0.3, in `configs/versions.conf`, and changes only when the pin moves. Its first login password shows once: `odysseus password`. Choosing it brings private search, which now also answers in the form Odysseus reads. Its browser tool, which lets the AI open and click through pages, is pinned as well: Playwright's 0.0.87, fetched once at install and checked against npm's fingerprint, and npm inside Odysseus stays offline, so nothing is downloaded when Odysseus starts. Odysseus asks before the AI reads your private things, runs code or sends anything once a page is in the chat. `settings.ini` in the models folder starts with your two models' settings from the trial, Qwen's sampling and the room measured on your card, waiting behind `;` until their files are there.
- Screen zoom from a round menu: Super+Shift+Z opens Kando, and Fit makes the window you are using fill the screen with its outline out of view, so a browser looks fullscreen while its window, and so its fingerprint, stays the same size; it cuts up to 10% of the window to fill the screen edge to edge, and a window shaped too unlike the screen is shown whole. Crop lets you draw a box with the mouse, and that box fills the screen. In and Out step closer or back, and Off goes back to normal. While zoomed the view stays put and the pointer moves inside it. How much one step zooms, how much Fit may cut, and the default zoom for `screen-zoom default` live in `~/.config/screen-zoom.conf`, or type `screen-zoom step 1.5` or `screen-zoom default 2`. Kando comes from Flathub, where its own website is verified for it, and runs only while its menu is open, so it takes no memory in between; it opens in about a second and a half. It no longer looks online for new versions and shows no tray icon.
- A second everyday VM beside the first: `DREAM_VM_NAME=dream-os-2 dream-vm.sh install`, then `virt`. Each has its own folder, disks, firmware settings, chip and copy watcher, so deleting either one in virt-manager leaves the other as it is.
- Sunshine's door in Gufw's list, its streaming ports only, closed until you open it there: Rules, +, Preconfigured, Sunshine. The list already had file sharing's doors (Syncthing, Samba, KDE Connect).
- Odysseus in the app launcher, with its own icon, and on Super+O: it opens in a window of its own, and Ctrl+C there, or closing the window, empties the graphics card. Only when Odysseus is one of the services.

### Changed

- Super on its own does nothing any more, so the launcher no longer opens by accident; Super+A opens it. In the theme Constellations a tap on Super brought the stars, and that is gone too: Super+/ brings their map. Super+L opens LibreWolf where it is installed, and no longer locks. Locking has no key of its own now: Ctrl+Alt+Delete and Enter, or 10 idle minutes. Settings, Keys can give it one.
- Dream feels quicker and softer: windows of the island are ready before you first open them, the glass behind the island follows it closely, closing fades, and locking and unlocking go through a short dark instead of a jump. Windows snap to the edges and to each other when you drag them, keys repeat sooner, the pointer hides while you type, the touchpad has a speed of its own, and games may use adaptive sync.
- Memory is compressed once instead of twice. Arch's kernel has zswap switched on, which sits in front of the compressed swap and does the same work again; with it off, a test VM short of memory went through its programs in 6 seconds instead of 9.
- The brightness no longer costs a fifth of a processor core all day. wluma looked at the screens and asked the monitors without a pause; Dream sets them when the level really changes.
- The install stick shows the Wi-Fi password while you type it, since the keyboard there may be QWERTY or Colemak, and wipes it after Enter. It says whether the Wi-Fi refused you or only the internet does not answer yet.
- `remote on` in a VM streams the screen you see in virt-manager, with what is open on it; before, the laptop got an empty second screen. On the PC it keeps a screen of its own, and what you open from the laptop now opens there.
- A Moonlight stream fills the laptop's screen in Dream, and Super and its shortcuts go to the PC while it does. Ctrl+Alt+Shift+Q leaves it.
- Dream: the wallpaper picker shows the pictures of the theme you wear, and only those. In the launcher the pointer no longer chooses a line by lying on it; a click and the wheel work as before.
- Docker starts with the first command that needs it, not at every start of the PC, where it held up the start until the network was there.
- The nightly copy that was missed while the PC was off waits up to eight minutes after the start, so it stays out of your login.
- A crashed program leaves a line in the journal and no longer its whole memory on the disk, and in the rewind points.
- Virtual machines reach none of your devices on the tailnet either.
- Portainer is a fixed version, since it can do anything on the PC.
- The music player's picture is shown only when it is already on this computer; Dream does not fetch one from the web.
- Your account leaves the libvirt and input groups, your call of 21 December, from your next login: virt-manager asks the admin password for the PC's own VMs, and a program can no longer read every key you type. VMs of your own never ask.
- The checks before each commit and on GitHub cover the Pi's scripts too.
- Choosing ComfyUI no longer brings in Docker; only Portainer, Invidious and Jellyfin need it. Its Docker stack is gone; an old container of it is taken away, its files stay.
- btrbk's list is written fresh by every run of `50-bkp-net`; it was written once and never again. The newest copy is always kept on the backup drive: a second copy on the same day was made on the data disk only and never sent.
- Pika Backup is no longer installed: btrbk makes the copies, and the report reads those. A Pika you have stays.
- Bluetooth is on, your call, 23 December; a device still gets in only after you pair it, and the machine stays hidden from others. The report no longer calls a running Bluetooth a finding, only a machine that shows itself to others.
- When the health check finds something, the next terminal says so in one line, once. It printed the whole list in every new terminal until the next check, up to 12 hours later.
- `rebuild --from 80-remote` asks about Sunshine again on a PC where it was turned down, so it can come later; `--only 35-tailnet` already did so for Tailscale. A machine installed hands-off asks nothing and says which line of `~/.install-config` to change instead.
- The laptop leaves out Obsidian, Pika Backup and btrbk, your call, 21 December: it is for reaching the PC, which keeps your notes and copies. Krita was out too and is back since 25 December, for the drawing tablet: Moonlight passes the pen on as a plain mouse, so pressure needs a program on the laptop itself. A laptop installed earlier loses them on a rerun; Obsidian's notes and each app's own files stay in your home. Snapper takes the laptop's home rewind point a day in btrbk's place, keeping 14 days and 8 weeks as btrbk did, and catches up as soon as a laptop that was off for days starts; the health check and the verify report look at those instead.
- The installer never erases the backup drive: a disk with a part named backup is refused as the system or the data disk. Keeping the data disk needs its part named cryptdata, not only locked, since the backup drive is locked too. Enter keeps the files when an earlier install's are there. The disk list shows each part's name, and the confirmation names them beside each size, since the PC's data disk and backup drive are both 1.8 TB.
- The laptop keeps to the open Intel and AMD driver, even beside an NVIDIA chip.
- Tailscale waits on the laptop too: its question now defaults to no on both machines, until slice 4 step 4 proves Tailscale beside Gufw and Mullvad. `bash ~/rebuild/scripts/run.sh --only 35-tailnet` turns it on.
- The test's stand-in backup drive has one part named backup, as your PC's HDD has.
- yay, which builds every AUR package, is built from one approved AUR recipe, 13.1.0-1, checked by its fingerprint, the way limine-snapper-sync's is; it used to be whatever the AUR held that day.
- ufw-docker, which runs as admin, comes from one approved commit, checked by its fingerprint before it is installed; it used to come from whatever its main branch held that day.
- The microcode package follows the processor, Intel's or AMD's, instead of always Intel's.
- OpenSnitch denies a question left unanswered, your call after watching it allow everything; before you log in, when its window is not open, it still allows, so updates, the VPN and the clock work from the start. To stop a program you trust from asking, answer it with forever and from this executable.
- Dolphin, the file explorer, opens tiled like every other window; HyDE floated it. Its copy and progress windows still float.
- The terminal opens tiled beside your other windows instead of maximized over them; it asked to open maximized, which is now ignored, as for Mullvad Browser.
- The window you are using is fully solid instead of HyDE's 90%; the others keep HyDE's 75%. It sits in your own `hyprland.lua`, which HyDE's updates leave alone.
- Desktop, Documents, Music, Pictures, Public, Templates and Videos are no longer made in your home folder, your call; Downloads stays. Each is pointed at your home folder, the way xdg-user-dirs turns one off, and removed while empty. HyDE's screenshots go to `~/Screenshots` and screen recordings to `~/Recordings`, each made when first used.
- Sunshine's ports are no longer open for good once a tailnet exists; its door is closed until you open it in Gufw, and a rerun of `rebuild --only 30-security` removes the old rules.
- `odysseus` opens Odysseus in LibreWolf, the second browser for local services, instead of the default browser, Mullvad Browser; without LibreWolf it uses the default as before.
- `odysseus` stays in its window after opening Odysseus, and Ctrl+C there, or closing the window, empties the graphics card; a second `odysseus` only opens the browser. `odysseus start` opens it and returns, as `odysseus` did.
- Notifications are wider, 500 px instead of HyDE's 300, with the title in bold on its own line, the text below, and how old it is on a line of its own. One about an error stays until you click it away; HyDE showed it for 5 s. An error is one whose title or text says error, fail, deny or denied; urgent ones already stayed.
- A download or build stops trying at once when trying again cannot help: the firewall said no, the name or address is gone, a login is wanted, or a download limit was hit; the reason is on screen. Anything else keeps its three tries. Podman tries once inside each of them, so an image gets 3 tries instead of 9.
- `rebuild` asks for the admin password only when sudo needs it, once, at the start, and keeps it for the whole run. A VM installed hands off and later given an admin password asked nothing and stopped, or asked mid-run once sudo's 5 minutes ran out.

### Removed

- The bright frame and the glow round the window you are in. The fine line, lit from above, is the one way now, also in games; Settings and "Try the looks" ask no longer.
- wluma and its helper ddcutil-service, on the PC: `25-shell` takes them away. Your settings for wluma stay if you had changed them.
- Mullvad's own window no longer opens at login. It kept 190 MB and up to a twentieth of a processor core busy unseen; Home in Dream does its work, and the launcher still opens it.
- HyDE and every other desktop, your call, 24 December: Dream is the only desktop the installer brings, with nothing to choose. The `desktop` command, stage `26-desktops` and MangoWM are gone, so an install has 12 stages, and a thirteenth, `36-away`, that waits until you ask for it. `rebuild` leaves a system that still runs HyDE as it is; a new install from the stick, keeping your files, brings Dream. `rebuild --only 25-shell` brings Dream up to date.
- Signal, on the PC and the laptop, with its shortcut. Your messages in `~/.config/Signal` stay.
- Dream's picker for emoji and symbols, and the date on its lock screen.

### Fixed

- A finger on the laptop's screen did nothing in the PC's picture: Hyprland drops every touch on a window that holds the pointer, as Moonlight does for games. Touch, mouse and pen now all work there, on the desktop and in games, with no key to press: the pointer is let go while nothing moves, and held again as soon as a mouse or the pen does. The laptop's own arrow stays out of sight over the picture, where it stood beside the PC's. With two screens, Ctrl Alt Shift M still turns touch on.
- The island comes out over a window that fills the screen, such as the PC's picture or a film. Hyprland gives what lies under it no more frames, so the question of the power button was there and nobody saw it.
- A laptop you open lights its screen. It had gone dark with the lid closed and stayed black until a key was pressed, and the power button, pressed to wake it, shut it down. That button now lights the screen, and opens the question of Ctrl Alt Delete when the laptop is unlocked; held for five seconds it still shuts down. The PC's button stays as it was.
- A laptop folded over while the PC's picture is on screen turns that picture too; the stream took the hinge for a shortcut of its own.
- A folding laptop whose motion sensor is silent for a while turns its picture again when the sensor speaks; the desktop gave up after ten seconds. An update leaves the running sensor service alone, and `dream check` says when the sensor is silent.
- An update no longer makes an open, folding laptop turn its picture at every tilt: the desktop remembers what the hinge said last.
- A new Bluetooth mouse or headset pairs from Dream's own page and stays: nothing on the computer said yes to a new one, so it connected, dropped and never came back.
- `dream set … false` in a terminal stored the word instead of switching the setting off.
- Mullvad Browser opened larger than a laptop's screen: its window had one fixed size. It is now the largest that fits the screen, still with a page in the round steps of 200 by 100 that keep you from standing out.
- The Pi that wakes the PC may be a first Zero W: the guide now names the 32-bit system, which every Raspberry Pi starts, the card's check refuses the 64-bit one, and the daily updates cover both.
- Tailscale came up after a restart only now and then: it started a moment before Mullvad had made its list of exceptions, and Mullvad then lets a program run without one and says nothing. It waits for the list now, looks that it is on it, and tries again until it is; `rebuild verify` and the health check notice when it isn't.
- Dream says when a card is put into a reader that is built in; it stayed silent, since Linux does not call such a card removable. A Raspberry Pi's card opens at the part you set up.
- A stick, card or drive with parts on it, as nearly all have, counted as empty in Dream's notice, without its name and without Open and Eject. Only one formatted as a whole was read. The laptop's own SSD, being on USB, stood in the list as well; now it does not.
- `remote forget` finds the Pi also when its card was written again and Tailscale calls it pi-1.
- Closing the Computer view while Processor, Graphics or Memory was open left its reader of programs running until the next time you opened it.
- The numbers of the Computer view stood still when the clock was set back, as after a start with a wrong hardware clock.
- The install stick refused the right Wi-Fi password when the network's name has a space in it. The menu wrote the password under a name iwd does not look for. Found and proven with two pretend Wi-Fi radios in the VM.
- A reinstall over a home where Mullvad's own switch had set its window to open at login no longer stops in `30-security`. The switch leaves a link to the very file the stage copied there, and `cp` will not copy a file onto itself. Found by the practice install on 24 December; `85-connections` did the same for OpenSnitch.
- A mistyped option, like `rebuild --list:`, no longer lands on the list of problems.
- A reinstall over a home you kept, found by reading every later stage against a real one on 24 December:
  - Your own places in the file manager, and its settings, stay. The standard ones went over them, and took out the two backup places added minutes before, on a new home too.
  - A first backup copy that was cut off, or is still being made, no longer stops `50-bkp-net` on every later run; neither does a backup drive that is not there. The stage says that the first copy can take an hour.
  - The December trial's own `odysseus` and `comfyui`, with their launchers, go aside into `~/.rebuild/trial-aside`; they answered instead of the new ones. A ComfyUI set up by hand in the same folder: you are told that its models and workflows are used, and that its node packs are not.
  - A VM's saved states come along: `rebuild stash` takes the list of them, `40-virt` puts it back once the VM is there. A VM's install disc in your home stays within its reach.
  - HyDE's colours for GNOME's newer programs go aside, so those follow Dream's theme. Programs from Flathub get to read the theme after a first install as well.
  - You are told once that what programs saved still opens with the old login password, and how to let your PIN open it.
  - Of two shell files with one name, HyDE's and an older one in your home, the newer is used; the other stays beside it.
- Found by a second reading of everything on 24 December, before the PC's own reinstall:
  - `rebuild stash` deleted every older system copy on the backup drive, also the one another install had made. After a reinstall that is all that is left of the system before, so it stays now. A copy that fails is said to have failed and is on the list of problems, and the PC stays awake while it is made.
  - The outside copy left out the saves of Windows games, which lie beside Steam's own games. They are in it now. It keeps the PC awake for its hours of copying, says when a drive is locked and can't show what is in it, and never picks a system copy that was cut off.
  - A reinstall that keeps your files looks at them before it erases anything: it says when no home has the name you typed, and asks when the stash is missing or older than a day.
  - `50-bkp-net` with a backup drive that does not answer makes the undo points at once; it waited for the drive again at every area. `70-docker` no longer stops when a ComfyUI from before has lost its node packs folder.
  - The closing words ask for lockdown mode only when it is off.
- Dream's Memory view adds up: under the three biggest programs come your other programs, the desktop and the system, and Linux itself, together all that is used. Before, only programs of yours were named. In the list of programs each fold says how much it holds, and memory moved out to swap no longer counts as used by a program.
- A VM that streams to the laptop keeps its way home on any network card. Started another way it got a second connection without it, and Moonlight could not connect.
- Invidious starts on a fresh install. Its database said it was ready during its own first setup, a second before it was, and Invidious gave up.
- Home folders with files of yours in them are left alone without the install calling that a problem.
- Dream over a home that had HyDE: HyDE's own shell and session files are put aside in `~/.rebuild`, not deleted. Every new terminal opened with HyDE's error lines before.
- Going back to a rewind point works to the end, also with the boot seal on. Three faults, all found by rehearsing it on 24 December: the rewound system started into a black screen, because a rewind point cannot be written to; a point from before an update held pacman's lock, so the start menu was never sealed again after a restore and the machine did not start; and the seal's check called a good menu bad inside a rewind point. A rewind point now has a layer in memory, a leftover lock goes at every start, and a menu that cannot be sealed is taken back.
- With the boot seal on, a restart or a power cut in the seconds after a new rewind point could leave a start menu that is not sealed yet, and then the machine refuses to start. It happened in the test VM on 24 December, right after an update. The last sealed menu now goes back in place first and the new one is sealed beside it; a full boot partition, a removed kernel or a missing sbctl also leave you a menu that starts.
- The boot seal signed three things it should not have: a menu entry pointing at a file it cannot look at, a fingerprint someone wrote into a remark, and a changed start line in an entry with genuine files. Someone holding the disk could have used them. All three are refused now, and a second menu placed in front of yours is moved aside.
- An update started inside a rewind point is stopped with a hint to restore it first. It would have vanished at the next start, while its kernel stayed behind on the start area.
- The stick's repair also helps after an update that was cut off in the middle: it brings back each kernel's recipe, its module list and drivers, the processor's own update, and Limine itself when the seal is off.
- `60-uprefs` had lost two parts by mistake on 23 December, in the commit about backups: Idle, with the laptop's lid that locks, and Zoom, with `screen-zoom`. Both are back. A laptop installed from that state stopped in `60-uprefs`.
- Dream's terminal showed solid boxes instead of letters: kitty 0.51.1 loses the letters it has drawn when its colours change while no terminal is open. The standing terminal now starts anew then, and other terminals keep running.
- Dream's screen recorder: it needs no video chip any more, so it works in a VM; the area picker goes away on the second press; stop is noticed at once.
- A new system on kept files starts with Bluetooth on again, as you chose; the note that it was done once lay in your home and outlived the system.
- `rebuild-update` names the stage for a new `backup`, `backup-check` or `outside.sh`.
- A Mullvad number that a program might print is blacked out in the logs before a stage ends.
- A copied password can be cleared again by the manager it came from.
- Libvirt's own address service no longer waits for an answer in OpenSnitch, so a new VM has a network.
- A notification whose picture does not exist shows no pink squares.

- Mullvad's plain connection never came up while OpenSnitch ran: OpenSnitch dropped the tunnel's own first packet without a question. It connects at once now.
- Tailscale let everything on the tailnet past Gufw, and beside Mullvad no name resolved and no device of yours answered. Gufw decides there now too, and both work together.
- Sunshine's own rule for a controller was hidden by an older, shorter one of the installer's.
- `odysseus password` could say "binary file matches" in place of the password.
- Arch's weekly refresh of pacman's keys was refused when nobody answered OpenSnitch's question, and with old keys updates get refused one day. It has a rule now, for root's copy of that program only.
- A fresh clone failed five of the Dream desktop's tests, because its three commands were not marked as programs in git.
- The tests for which drive may be erased counted only their last line; every line counts now.
- A changed OpenSnitch rule was deleted by OpenSnitch the moment it was replaced, so a rerun could stop or lose the rule. Rules are now written over in place.
- A second run of `rebuild` called a working search broken: OpenSnitch asked about the look at this machine itself, and about systemd's helper that hands a visit on to search. Both have a rule now, the first only while the run lasts.
- Bluetooth comes on once on machines installed before 23 December too.
- A copy stopped half way is cleared before the next one.
- A health check that ran while the computer was switching off found everything stopped and left false alarms behind. It says nothing at such a moment now.
- The install hung at "build limine-snapper-sync" on a machine that asks for the admin password, as the laptop did on 22 December: makepkg 7.1 asks for it again, and under the build's time limit no key reaches the question. Builds now use the password given at the start. The test VMs never ask for one, so they never showed it.
- A VM that streams to the laptop sent its answers into Mullvad's tunnel, so Moonlight heard nothing. `80-remote` gives such a VM a route that keeps answers to home networks numbered 192.168 out of the tunnel; everything else stays in it, and a real PC gets no such route.
- The stick's Wi-Fi step could not use a password with a backslash or a space in front. It now also says that the password stays hidden as you type.
- The Mullvad account number went to Mullvad's login as an argument, so sudo wrote it into the system log and any program could read it while the login ran. It now goes in on the login's input.
- The installer could be told to erase the USB stick it runs from; it now refuses that disk.
- The PC asked for and answered names on the home network, by LLMNR and multicast DNS, the systemd defaults: that tells every device there its name, and an LLMNR answer can be faked to catch a login. Both are off; the tailnet has its own names. The report says which.
- The report said OpenSnitch allows a question left unanswered; it read the watcher's setting for before login. It now reads the question window's, a no since 12 December.
- Each reinstall added one more start entry to the PC's firmware; the old ones are now removed first.
- Steps and sixteen checks wrote to fixed file names in /tmp, which anyone on the machine could make first; the steps use a fresh file of their own, the checks none. `desktop try ml4w` gives its download a time limit.
- A second `rebuild` with nobody at the PC could hang: HyDE's idle timer put the machine to sleep mid install, and OpenSnitch asked about git, got no answer and refused HyDE's theme downloads. While `rebuild` runs, sleep is blocked (the screen still dims and locks) and only what it started may reach web ports without asking; both end with it. HyDE's installer has 90 minutes at most, and past that everything it started is stopped too.
- HyDE's installer failed whenever it ran a second time, so a rerun of `20-desktop`, or a reinstall that keeps your home, stopped there: it updates oh-my-zsh without saying where that is, and the update then worked on HyDE's own folder. It is told now.
- The report, and the check at the end of three stages, could call a good boot menu bad in the moment a new snapshot was being worked into it; they look again first. The check that Mullvad connects by itself could never fail; it can now.
- OpenSnitch 1.7.2 sometimes stops watching its rules folder as it starts, and new rules then go unread until the next start. The stages that write rules check its log and start it again when it missed one.
- A reinstall that keeps your files now proves the passphrase opens them before anything is erased, splits the laptop's SSD in one step so a power cut can't leave it half done, and moves the old `~/rebuild` aside instead of deleting it.
- The stash made before a reinstall deleted the last one first, and stopped half way on a machine without SSH keys. The new one is made beside it and takes its place only when whole. It also holds your VMs' chips and firmware settings, which `40-virt` puts back, and the data of the services you host; that data from before a reinstall goes to a dated file no later stash touches. SSH's keys are found when their folder is closed to you.
- Your Hyprland files are copied right before HyDE's installer runs and compared with that. Before, the stash's copy was used, and one from weeks ago went over newer edits.
- VMs from the stash go back once on each install: a rerun no longer brings back one you deleted, a second reinstall does bring them back, and one that could not be put back stays in the stash.
- `rebuild` ends with a failed exit code when a stage did not finish, and the VM test with one when that happens or the report calls something wrong; both used to end as if all was well.
- At a keyboard HyDE's installer has no time limit, it waits for your answers; hands-off it stops after 90 minutes and clears pacman's lock before the next try.
- Mullvad's answer to a login names the full number, and it went into the stage's log; it is no longer shown or kept, and only the stage that logs in is handed the number. A device removed on Mullvad's website counted as logged in; it logs in again.
- `rebuild --only` marked every other stage as done, so one that never ran was skipped from then on. Ctrl+C in a stage carried on with the next. The problem list lost what was found before a restart.
- `rebuild-update` threw away local edits and commits that were never pushed; both are kept, and it names the stages to run again, for a changed helper or settings file too.
- The first health check called Tailscale broken on every laptop install, because it ran before the Tailscale stage. A kept data disk made it call the backups broken.
- On a PC without an NVIDIA card, and on the laptop, Steam brought NVIDIA's Vulkan driver; Intel's or AMD's goes in first.
- Dolphin's settings and places you changed were put back at every rerun; yours are kept.
- Each rerun made one more baseline snapshot, pushing out old ones, and restarted Docker with everything in it; only when needed now.
- The firewall goes up before Mullvad, so a login that fails never leaves the machine without it.
- Logging in by itself started plain Hyprland instead of HyDE's own session, so from 10 December nothing in the autostart folders started: OpenSnitch's question window, Mullvad's app, the chip question and the boot menu's alarms. It starts HyDE's session again, and Hyprland no longer starts Mullvad's app a second way.
- Shutting down took about 90 s in HyDE's session: your login closes only once every app has quit, and 1Password ignored the request for the full 90 s systemd gives an app you open. Every app now gets 3 s, opened or autostarted, then it is closed hard, and a login session gets 5 s.
- SDDM logged its helper as crashed at every shutdown, on the PC too: systemd sends login sessions a hang-up signal right after the stop request, and SDDM's helper, which handles only the stop request, died of it before it could end your login. Login sessions get no hang-up signal now, and with the 3 s for apps the login always ends properly within SDDM's own 5 s, also with an app that hangs.
- Shutting down often waited 5 s for OpenSnitch, in 11 of 19 shutdowns in the VM: it takes its firewall rules away, then closing its packet queue can hang until its own timer quits it after 5 s. A small stop helper now ends it half a second after its rules are gone, and leaves it be while they are still there. In the VM every stop took under 1 s, and a whole shutdown about 1.3 s instead of about 6 s.
- The VMs' desktop waited 5 to 10 s at every boot: HyDE's session starter waits for the system to finish starting, and the VM's test service waited for the internet, which comes only once Mullvad's tunnel is up. The service now takes its fresh copy and checks for a test first, both from your PC over the VM's own link, and waits for the internet only when a test or install steps need it. In the VM the bar now shows about 4 s after the disk is unlocked, instead of about 8 s.
- Firewall Configuration (Gufw) opens from the app launcher. After the admin password no window came, because Hyprland's X11 bridge turns root away; it now opens as a Wayland window, and only on the screen of whoever typed the password.
- The services you host can go online with OpenSnitch on: Podman's downloads and daily updates, and search's own traffic through Podman's network helper, were asked about, and a question left unanswered is a no, so a rebuild of 70-docker failed every download, about 30 s a try, and a nightly update would have failed with nobody there to answer. Two rules in 85-connections let them through: Podman held to the selfhost account and to https, so Podman from your own account still asks, and the network helper by name, since OpenSnitch did not always see its account and a question about it could never say which container asks.
- Rerunning 70-docker while search or Odysseus was in use failed at its doorbell: systemd refuses to restart a doorbell while its link is open. The link is closed first now; the service keeps running.
- An update with a new kernel could end in a "Failed: limine-header-fix with exit code: 3" notification while the boot menu was fine: the snapshot watcher ran the boot menu tool in the same second as pacman's own run. Mid update, the watcher's run now waits in the background until pacman is done, then takes its turn on the boot partition.


## slice-3, 11 December 2026

Slice 3, System: done in a virtual machine on 11 December 2026.

### Added

- MangoWM beside HyDE on the login screen, from Arch's repo, on hold and off by default since 10 December: `WANT_MANGO=on rebuild --only 26-desktops` adds it. It keeps its own settings: Mango's defaults, with Colemak typing, kitty on Alt+Return, and GNOME's admin pop-up, which asks the admin password and refuses the PIN. HyDE's own pop-up lost every click to the window under it in Mango.
- The AUR list, `configs/aur.conf`: every AUR package the PC may have, by name, each with its reason. The installer builds only names on it, and `rebuild verify` flags any other AUR package. Two, wluma and ddcutil-service, are on it only until slice 5 takes them off.
- Prism Launcher, for Minecraft, as a Flatpak from Flathub. Worlds from a copy installed another way move into the Flatpak once.
- Type the PIN once: after the PIN opens the disk at power-on, the desktop opens by itself and your saved passwords unlock with the same PIN. The lock screen still asks it. Only on an encrypted system disk. The kernel deletes the PIN 2.5 minutes after you type it.

### Changed

- SSH takes keys only from the start, not only once a laptop key is there. The PIN is also the login password, and over SSH it could be guessed slowly at 3 tries per 10 minutes, each lockout shutting the login screen too. The laptop's key is now added at the PC, since `ssh-copy-id` needs a password. A rerun reloads SSH, so the new settings take hold at once.
- Mullvad Browser is a Flatpak from Flathub, like 1Password, instead of an AUR build. Its AUR build goes once the Flatpak is in, and the Flatpak is the default browser and Super+B. Flathub's copy is packed by the community from Mullvad's own file, checked against Mullvad's fingerprint, and isn't verified by Mullvad. Sunshine stays an AUR build, `sunshine-bin`, your call: its Flatpak may run commands outside its fence.
- Private search runs without Docker, under its own account, selfhost, which nobody logs in to, and only while you use it: opening http://127.0.0.1:8080 starts it in about 3 seconds, and it stops after 15 idle minutes. It updates itself daily at 4:30 and goes back to the version before if a new one fails its health check. Its downloads sit outside the rewind points. Docker is installed only for a service that still needs it: Invidious, Jellyfin, ComfyUI or Portainer.

### Removed

- The Docker setup for private search, and its Valkey, which search never used.


## slice-2, 8 December 2026

Since 16 November 2026: the virtual machine test, slice 1 (from the Arch ISO to the first boot, passed in a virtual machine on 29 November), Groundwork (finished 6 December) and slice 2, Disk and Boot (passed in a virtual machine on 8 December).

### Added

- Rewind points for your whole home folder, for modding: Btrfs Assistant makes one with a click and brings back one folder or all of home. They sit beside home on the data disk, so bringing back all of home keeps them. 40 are kept, and 20 while the disk is under 20% free. Btrfs Assistant is told where home's rewind points sit, so Browse/Restore shows them.
- Fresh copies for the everyday VM started from virt-manager: after `dream-vm.sh virt`, a watcher of your own hands it the scripts as they are at each boot, a restart from inside it included, as `dream-vm.sh` does.
- Sound in the everyday VM: a sound card whose sound virt-manager plays on your PC, beside the PC's own. Inside the VM the card wakes PipeWire itself instead of a timer, which takes away most of the stutter without adding delay.
- A stand-in backup HDD in the VM test, made like yours, so putting the backup drive back after a reinstall is tested too.
- The boot seal, `seal on`: your own Secure Boot keys plus Microsoft's certificates, Limine signed and carrying the boot menu's fingerprint, and a fingerprint on every boot file, so a file changed while the PC was off is refused. Hooks keep it in step after every update, new rewind point and initramfs. On the real PC it goes on by hand; the hands-off VM test turns it on itself.
- Tests for the helpers every stage uses: 17 bats tests in `tests/`, run before each commit that changes the library or the tests, and on GitHub.
- Checks before each commit and on GitHub after each push: ShellCheck for script mistakes, gitleaks for secrets.
- A time limit and three tries for every download and AUR build; a download that stops moving for a minute is cut off.
- `vm-test.sh run --until STAGE`, to stop a test after a chosen stage.
- Chip-and-PIN unlock for the encrypted system disk, a separate admin password, and a spare kernel.
- A question to re-pair the chip after a start where it stayed shut.
- Checks of the rewind points in the boot menu, the Limine rewind add-on pinned, and Pika Backup.
- A hands-off virtual machine test (`vm-test.sh`), a first-boot test, and an everyday virtual machine.
- A verify report, `rebuild verify`, of what works and what does not.
- Extra desktops beside HyDE, and `desktop try`, `back` and `keep` for Hyprland setups like HyDE.
- A connection watcher, a firewall window, and an editable Flatpak list.
- The plan, the machine snapshot and this change log.

### Changed

- Rewind points you make go by themselves: Btrfs Assistant's New gave them no cleanup rule, so they were kept for ever. Each new one now gets the number rule a moment after it appears, so the system keeps its newest 10 and home its newest 20 to 40; right-click, Remove cleanup algorithm keeps one for good.
- 1Password is a Flatpak from Flathub, where 1Password's own website is verified for it, instead of an AUR build; Super+P opens it, and the AUR build is removed once the Flatpak is in. Sandboxed, it can't reach the browser add-on, which signs in on its own.
- The verify report's gaps follow the plan: a gap is on the plan and not built yet, no longer a wish from the old SPEC. Its copy lines check Pika's two copies, to the HDD inside and to the external drive, by age and schedule; the idle lock line shows the lock time in use and turns bad when nothing locks; the Arch-way apps line is info. Two old SPEC wishes are dropped, since Pika already covers them: a reminder when the external copy is due, and the files a backup could not read.
- SSD trim is on: the installer lets trim through the encryption of the system and data disks, a choice each disk keeps in its own header, and btrfs hands freed space back to the SSD as it goes. Someone holding a disk can see how full it is, never what is on it. The report's trim line checks every layer instead of a weekly timer.
- The data disk and the backup HDD open in a moment: each key file's slot gets a light lock and is tried first. They took 5.9 s and 7.9 s at every start. The backup HDD now stays locked until a backup reaches for it, and locks again after 10 idle minutes.
- A newly installed test VM gets the firmware with Secure Boot, in setup mode, ready for the seal; a VM installed before keeps its plain firmware, so its PIN still opens its disk.
- HyDE comes from its release v26.08.21, not its newest code, and the report checks it.
- OpenSnitch lets the system's own helpers through without asking.
- No monitor is named in the repo; nwg-displays keeps the screen layout.
- The git history was rewritten on 6 December 2026, so every commit ID changed; a copy cloned before then needs a fresh clone.
- GitHub shows the `installer` branch by default.

### Removed

- VSCodium, from the user apps.

### Fixed

- Btrfs Assistant no longer warns about mounting by subvolid before a restore: every btrfs mount in fstab goes by name, and the data disk's top is `subvol=/`.
- Closing the VM's window left the copy of the scripts being served, so a later start from virt-manager took that old copy; the server and the chip now stop with the VM.
- The health check no longer warns that the boot menu needs fixing while the menu is only being rewritten. Snapper's cleanup and the health check both run 10 minutes after boot, and the check could read the menu in the second between its two writes. A failing boot menu check now looks again for up to 90 seconds, and for up to 15 minutes while an update runs, before it warns; the warning no longer points to a guide that was never written.
- A fresh install now has the theme's window look: rounded corners, borders, gaps and blur. HyDE's installer skipped writing it, because without a desktop session it can't tell where Hyprland's config is, and nothing wrote it later, so the windows came out square. The install now runs HyDE's own theme switch again, told where that config is.
- Putting the backup drive back after a reinstall read `/etc/crypttab`, which only root can read, without sudo, so it could add the drive's line twice.
- The chip check now notices the chip staying shut after the seal goes on or a BIOS update, which today's systemd logs in other words, and 30-security installs `jq`, which the check needs, instead of counting on HyDE to bring it.
- Ctrl+C during a step now stops its command too, and the stage summary says it was Ctrl+C.
- Checks that could fail at random when `grep -q` read from a pipe, found by ShellCheck 0.12.0.
- HyDE's Cantarell font comes from Arch's repo, since GNOME's server refused HyDE's download, and HyDE's installer gets three tries.


## Before 16 November 2026

The installer from the Arch ISO (`iso.sh`) and its numbered stages: base system, HyDE desktop, Mullvad VPN and firewall, virtual machines, snapshots and backups, apps, Docker services, remote play with Sunshine, Tailscale, and a health check. Written from 25 August to 1 October 2026; the commits hold the detail.
