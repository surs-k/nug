# Testing the install

How to prove the install does what you want, before it touches the real PC.

## The one command

```bash
bash ~/rebuild/scripts/vm-test.sh run
```

It builds a throwaway virtual machine with three blank disks (system, data, and a stand-in for the backup HDD), installs the whole system into it hands off, runs every stage, and prints the verify report. No root needed. Nothing outside `~/vms/test` is touched. `~/vms` is a btrfs subvolume of its own, so your home folder's snapshots and backup copies skip the VMs.

Full runs took 25 and 41 minutes on 6 December 2026; a slow download can stretch that, and each download has a time limit. To stop after a chosen stage, add `--until`: `--until 20-desktop` took 12 minutes. It needs an Arch install ISO; it looks in `~/Downloads` and `~/firelink/vm-storage/iso`, or pass `--iso FILE`.

## Then look inside

```bash
bash ~/rebuild/scripts/vm-test.sh open
```

The installed system opens in a window. At start it asks the PIN, then you log in with the same PIN; both are `AUTO_PIN` in `scripts/vm-answers.conf`, and the admin password is `AUTO_ADMIN`. Every desktop you chose is in the session list on the login screen.

| Command | Does |
|---|---|
| `vm-test.sh run` | Install from scratch and fetch the report |
| `vm-test.sh run --until 20-desktop` | Same, but stop after that stage |
| `vm-test.sh run --first-boot` | Install, then test only the first boot: chip and PIN (one wrong PIN first), spare kernel, PIN login, admin password |
| `vm-test.sh run --desktops plasma,gnome` | Same, with those extra desktops |
| `REBUILD_VM_DIR=~/vms/laptop vm-test.sh run --laptop` | The laptop install: one disk on USB, as the external SSD is, and no self hosting. Give it its own folder |
| `REBUILD_VM_DIR=~/vms/dream-test vm-test.sh run --dream` | The install with Dream, your own desktop, and no HyDE at all. Also with `--laptop` and `--stick`. Give it its own folder |
| `VM_HEADLESS_GL=1 vm-test.sh probe FILE` | The VM gets the 3D card virt-manager gives the everyday VMs, with no window; Sunshine needs it to see the screen |
| `vm-test.sh stream on` | Passes Sunshine's streaming ports from this PC's address at home into the running test VM; `stream off` takes them away, `stream status` says which. `STREAM_ADDR=127.0.0.1` passes them on this PC only, for a second test VM |
| `vm-test.sh run --stick ~/vms/stick/dream-os-DATE.iso` | Starts from the install stick `stick.sh build` made, through the VM's firmware as a USB disk, and pulls it out once it has copied itself in. Also with `--laptop` and `reinstall`. |
| `vm-test.sh reinstall` | Installs once more over the last run's disks, keeping the files. With `--wrong-pass` it has to refuse, with nothing erased |
| `vm-test.sh open` | Start the installed VM in a window |
| `vm-test.sh report` | Show the last report again |
| `vm-test.sh log` | Follow what the VM prints |
| `vm-test.sh shot` | Save a picture of the VM screen |
| `vm-test.sh stop` | Switch the VM off |
| `vm-test.sh clean` | Delete the VM and its disks |

To change what the test installs, edit `scripts/vm-answers.conf`. Those are the same answers a real install asks you for.

## The verify report

```bash
rebuild verify
```

Runs on the VM and on the real PC. It changes nothing. It reads the system and says, in groups, what is true right now:

| Group | Answers |
|---|---|
| Security | Who can get in: disk encryption, how disks unlock, firewall, what listens, remote login, admin rights |
| Privacy | What leaves the PC: VPN, name lookups, services open to the network, everything that runs without you |
| Sandbox | What each app can touch: which apps are fenced off, which are published by their own author, which can read your whole home folder |
| Recovery | Undoing a mistake: system snapshots, home snapshots, copies on a second disk |
| Performance | Startup time and its slowest parts, memory and its largest users, disk, graphics driver, logged errors |
| Desktops | What you can log in to |

Each line carries one of these:

| Mark | Means |
|---|---|
| `ok` | As wanted |
| `look` | Works, but worth your eyes or a decision |
| `bad` | Not as wanted, and it weakens something |
| `gap` | On the plan, not built yet |

Under each line: **why** it matters, and **check**, the command that shows the same thing, so nothing has to be taken on trust.

The report is saved to `~/rebuild-report.txt`. It holds no addresses, serials, or keys.

## Desktops

```bash
desktop
```

Lists everything, with what each is like. Also in the app launcher as **Desktops**.

### Hyprland setups like HyDE: try, then go back

These are finished desktops other people publish on GitHub: illogical-impulse (end-4), ML4W, Caelestia, JaKooLit. They all write into the same settings folders HyDE uses, so one replaces the other while you try it.

| Command | Does |
|---|---|
| `desktop try end4` | Takes a snapshot, then runs that setup's own installer |
| `desktop back` | Puts everything back the way it was before the trial |
| `desktop keep` | Stays on the trial and deletes the snapshot |

What `desktop back` returns: every hidden settings folder in your home, the packages (added ones removed, removed ones reinstalled), system settings files the installer changed, and your login shell. Then restart.

What it never touches, in either direction: Documents, Downloads, and every other visible folder.

Changes to app settings you make during a trial are undone with it. A trial is for looking, not for working in.

The installers are other people's programs. They ask their own questions and for your password. Try a setup in the test VM first: `vm-test.sh open`, log in, open a terminal, `desktop try NAME`.

To add a setup to the list, add one line to `SETUPS` at the top of `scripts/desktop.sh`.

### Classic desktops: add beside HyDE

Plasma, GNOME, COSMIC, Niri, Sway, Xfce. These keep their own settings, so they sit beside HyDE as extra choices on the login screen.

| Command | Does |
|---|---|
| `desktop add plasma` | Installs it and puts it on the login screen |
| `desktop remove plasma` | Removes it and exactly the packages it brought in |
| `desktop restore plasma` | Puts shared settings back as they were before it was added |

To switch: log out, pick from the list on the login screen, log in.

## Windows for seeing and changing things

All four are in the app launcher.

| Window | Shows | Change it there |
|---|---|---|
| OpenSnitch | Every connection, by program, as it happens. Asks the first time a program reaches out | Allow or refuse a program; your answers become rules |
| Firewall Configuration (Gufw) | Whether the firewall is on, and every rule for what may come in | Add or remove a rule |
| Flatseal | What each sandboxed app may touch: files, network, devices | Switch any permission off |
| Warehouse | Every sandboxed app and the data it keeps | Remove an app with all its data |

OpenSnitch asks the first time one of your programs reaches out. A question left unanswered for 30 seconds is a no (your call, 12 December). The system's own helpers, and the services you host, have rules and never ask. Before you log in, while its window is closed, an unanswered connection is allowed, so updates, the VPN and the clock work from the start.

## Adding and removing apps

Apps installed as Flatpaks are sandboxed, and removing one removes its data too. The list is `configs/flatpaks.conf`, one app per line:

```bash
rebuild --only 60-uprefs
```

installs whatever the list holds. Apps installed the Arch way (Steam, browsers, the system itself) are not sandboxed, and removing one leaves its settings in your home folder. The verify report counts them.

## Your everyday VM

A second VM to live in and change as you go: the same install, in a folder of its own, `~/vms/dream`, which a full test never wipes.

```bash
bash ~/rebuild/scripts/dream-vm.sh install
```

```bash
bash ~/rebuild/scripts/dream-vm.sh
```

The first installs it, about as long as a full test. The second opens it. `dream-vm.sh stop` switches it off, and every `vm-test.sh` command works the same way on it.

`~/vms` is a btrfs subvolume of its own with copy-on-write off. Your home folder's snapshots and backup copies skip it, and its disk files stay fast.

A change you want to keep goes into the scripts. The VM takes a fresh copy of them at every start, and `rebuild --only STAGE` inside it applies that one stage; `dream-vm.sh again` runs them all. A change made by hand inside the VM stays there but is not in the scripts.

Run one VM at a time: they share the test server and your memory. The hands-off differences below apply to it too.

A black window is usually the VM's screen asleep: move the mouse over it or press a key. `--no-gl` draws without the graphics card's help and works too, but admin pop-ups cannot draw there, so anything that asks the admin password waits for a window you never see.

### Stream it to the laptop

Until the PC's own install day, the real laptop can stream a PC VM, dream-os-2 for example, the way it will stream the PC later. Nothing outside your PC reaches a VM by itself, so one command asks QEMU, the program that runs the VM, to pass Sunshine's six streaming ports from the PC's address at home into it. Start the VM in virt-manager first, then:

```bash
DREAM_VM_NAME=dream-os-2 bash ~/rebuild/scripts/dream-vm.sh stream on
```

It prints the PC's address for Moonlight. While the PC still runs its old system, it also prints two `sudo ufw` lines that open the same ports to the home network only; after the PC's day it is Sunshine's door in Gufw.

The everyday VMs were installed hands-off with Sunshine turned down, and a hands-off install asks nothing, so the first time only, inside the VM:

```bash
sed -i 's/^WANT_SUNSHINE=.*/WANT_SUNSHINE=yes/' ~/.install-config
```

```bash
rebuild --from 80-remote
```

Then in the VM: `remote on` (or `remote game` to play), and Sunshine's door in Gufw (Rules, +, Preconfigured, Sunshine). Pair once: Moonlight on the laptop, +, the address. It shows four digits; type them into Sunshine's page in the VM, `https://localhost:47990`, which asks for a username and password the first time. If pairing stalls, remove the PC in Moonlight and add it again.

`stream off` with the same name takes the ports away and prints the two lines that close the PC's firewall again; switching the VM off ends it too. If the PC's own Sunshine is on, `stream on` says so: the ports are the same, so `remote off` on the PC first. The VM's Sunshine has no graphics card to encode with and uses the processor instead, so expect a softer picture and more delay than from the real PC.

Proven between two test VMs on 21 December 2026: Moonlight in the laptop VM paired with Sunshine in the PC VM and showed its screen, through this PC.

## Bringing something back

| What went wrong | What to do |
|---|---|
| The system won't start, or an update broke it | Restart and tap the down arrow: Snapshots, then the second line, the one from before the update. Its desktop offers Restore now; or type `sudo limine-snapper-restore`, then r. It restarts by itself |
| It won't start and the menu is gone or no use | Start from the install stick, pick 5, repair, and type the spare passphrase. It makes the start files and the start menu again and erases nothing. With the seal on, turn Secure Boot off in the board's setup first, and on again after |
| A file or folder in your home is gone | Btrfs Assistant, Snapper tab, home; on the PC also copy it out of `/mnt/data-root/.btrbk` |
| One part of the system is broken | `rebuild --only STAGE` puts that part back, your files stay |
| You are about to reinstall | `rebuild stash` first, VMs shut down; then answer yes to keeping your files |

## What only the VM test changes

Hands-off mode gives the test VM passwordless admin rights and a service that carries the install on after each reboot. Both are refused on real hardware, and the report flags them. A real install asks you everything once, as before.

A newly installed test VM also turns the boot seal on by itself, in 10-base; on your PC that is `sudo seal on`, by hand. So the restart after the desktop stage asks the spare passphrase once, which the test types, and 30-security pairs the chip again with the test answers. The report counts that one passphrase as expected; a second one is a failure.

Before the first stage, the VM turns its blank third disk into a stand-in for your backup HDD, made the way that drive was: its key file's slot under the slow lock, second in line, and the lines `stash.sh` keeps. So 50-bkp-net puts the drive back as it does after a reinstall, gives its key the light lock, and makes it open only for a backup. This is `vm-backup-standin.sh`; it touches only a disk with nothing on it, and only in a VM.

## What the VM cannot show

- The NVIDIA card, monitors, sound, and game performance.
- The VPN connected: the test has no account, so the VPN lines read as not connected.
- Secure Boot with your real firmware.
