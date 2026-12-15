# Changelog

What changed, newest first, in the form of [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). A git tag marks the end of each slice of the plan; the first, `slice-2`, holds everything from 16 November 2026 to the end of slice 2.


## Unreleased

Slice 4, Internet, remote and local AI, is next. It becomes `slice-4` when slice 4 ends.

### Added

- Odysseus, the AI workspace, with llama.cpp running your own models, under search's account, selfhost, and only while you use it: opening http://127.0.0.1:7000, or typing `odysseus`, starts it, and it stops 15 minutes after your last visit. llama.cpp empties the graphics card after 5 idle minutes, and `odysseus stop` empties it at once. Models are `.gguf` files you drop in `/home/ai/models`; `settings.ini` there holds a model's own settings. Odysseus is pinned to the version tried on the real PC, 1.0.3, in `configs/versions.conf`, and changes only when the pin moves. Its first login password shows once: `odysseus password`. Choosing it brings private search, which now also answers in the form Odysseus reads. Its browser tool, which lets the AI open and click through pages, is pinned as well: Playwright's 0.0.87, fetched once at install and checked against npm's fingerprint, and npm inside Odysseus stays offline, so nothing is downloaded when Odysseus starts. Odysseus asks before the AI reads your private things, runs code or sends anything once a page is in the chat. `settings.ini` in the models folder starts with your two models' settings from the trial, Qwen's sampling and the room measured on your card, waiting behind `;` until their files are there.
- Screen zoom from a round menu: Super+Shift+Z opens Kando, and Fit makes the window you are using fill the screen with its outline out of view, so a browser looks fullscreen while its window, and so its fingerprint, stays the same size; it cuts up to 10% of the window to fill the screen edge to edge, and a window shaped too unlike the screen is shown whole. Crop lets you draw a box with the mouse, and that box fills the screen. In and Out step closer or back, and Off goes back to normal. While zoomed the view stays put and the pointer moves inside it. How much one step zooms, how much Fit may cut, and the default zoom for `screen-zoom default` live in `~/.config/screen-zoom.conf`, or type `screen-zoom step 1.5` or `screen-zoom default 2`. Kando comes from Flathub, where its own website is verified for it, and runs only while its menu is open, so it takes no memory in between; it opens in about a second and a half. It no longer looks online for new versions and shows no tray icon.
- A second everyday VM beside the first: `DREAM_VM_NAME=dream-os-2 dream-vm.sh install`, then `virt`. Each has its own folder, disks, firmware settings, chip and copy watcher, so deleting either one in virt-manager leaves the other as it is.
- Sunshine's door in Gufw's list, its streaming ports only, closed until you open it there: Rules, +, Preconfigured, Sunshine. The list already had file sharing's doors (Syncthing, Samba, KDE Connect).
- Odysseus in the app launcher, with its own icon, and on Super+O: it opens in a window of its own, and Ctrl+C there, or closing the window, empties the graphics card. Only when Odysseus is one of the services.

### Changed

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

### Fixed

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
