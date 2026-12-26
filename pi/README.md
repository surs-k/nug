# Starting the PC from away

You type `pc` on the laptop, wherever you are. A Raspberry Pi with Wi-Fi, a Zero W or a newer one, is always on at home and wakes the PC. If the PC was switched off, it asks for your disk's PIN on the laptop. Then it locks, and its screen opens on the laptop.

You need the Pi, its power supply, a microSD card of 8 GB or more, the PC on a network cable, and Tailscale on the PC and the laptop: `rebuild --only 35-tailnet` on each.

## The laptop's key

1. On the laptop, type `rebuild --only 36-away`. It puts the command `pc` there and the file `laptop-key.pub` in your home folder, and shows the last six letters of that key.
2. Copy that file onto a stick. It is not secret.
3. Plug the stick into the PC and open it once in Files.
4. On the PC, type `rebuild --only 36-away`. It shows six letters too. Type `y` when they are the same.
5. Restart the PC and press Del again and again, until its setup screen comes. F7 shows all settings. These are the ones that matter:

   | Where | Setting | Value |
   |---|---|---|
   | Advanced, APM Configuration | ErP Ready | Disabled |
   | Advanced, APM Configuration | Restore AC Power Loss | Power On |
   | Advanced, APM Configuration | Power On By PCI-E | Enabled |
   | Boot, Boot Configuration | Fast Boot | Disabled |
   | Boot, Boot Configuration | Wait For 'F1' If Error, if it is there | Disabled |

   The board's manual prints only the first name; the other four come from ASUS's help pages and manuals of its sister boards. Leave out what is not there.

6. Press F10 to save. The PC starts as always.

## Card

On the laptop, or on the PC if that has a card reader. A card that was in the Pi before is written anew as well: everything on it goes.

1. On the laptop, with the PC on, type `pc setup`. It asks which one the PC is and your name there. It will say that no Pi is there yet; that is right for now. On the PC, skip this.
2. Shut the Pi down if it runs, take its card out and put it into the laptop's reader. Unplug other USB drives you don't need.
3. Type `sudo pacman -S --needed rpi-imager`, then `env -u DISPLAY rpi-imager`. From the launcher its window would not open. It asks for your admin password. When the connection window asks about it, allow it.
4. Choose your Pi. Its name is printed on the board: Zero W and Zero 2 W are two different ones, and the first is under Raspberry Pi Zero.
5. Choose Raspberry Pi OS (other), then Raspberry Pi OS Lite (32-bit). It runs on every Raspberry Pi; the 64-bit one does not start on a Zero W.
6. Choose the card. On the laptop it is called Internal SD card reader. Leave "Exclude system drives" on.
7. Skip the customisation, and write.
8. Pull the card out and put it back in.
9. Open `bootfs` in the file manager.
10. Type `bash ~/rebuild/scripts/pi.sh write /run/media/$USER/bootfs`. It asks for your Wi-Fi. On the laptop it gets the rest from the PC; on the PC, press Enter for the two keys.
11. Eject the card.

If the laptop can't reach the PC: copy `cmdline.txt`, `config.txt`, `user-data`, `network-config` and `meta-data` from `bootfs` into a new folder on a USB stick. On the PC, type `bash ~/rebuild/scripts/pi.sh write` followed by that folder, and press Enter for the two keys. Copy `user-data`, `network-config` and `meta-data` back onto `bootfs`, then delete the folder: it holds your Wi-Fi password.

## Pi

1. If Tailscale's Machines page still lists an old `pi`, remove it there. Then put the card in the Pi and plug it in.
2. Wait ten minutes, on a Zero W up to half an hour. It sets itself up and restarts once. A light that flashes a number of times, pauses and starts over means that it can't start: seven is a card with the wrong system.
3. Open your router's page and find `pi` in its list of devices, with its address.
4. On the PC, type `ssh pi@` followed by that address, and answer `yes`. If it says that the key has changed, the PC knew this Pi before: type `ssh-keygen -R` followed by the address, and try again.
5. Type `sudo tailscale up`. If it says "command not found", wait five minutes more.
6. Open the link it shows, and approve the Pi.
7. On [Tailscale's Machines page](https://login.tailscale.com/admin/machines), open the menu beside `pi` and choose Disable key expiry. Do the same for the PC. Without this they drop off after 180 days.

## Laptop

1. With the PC on and you logged in there, type `pc setup` and answer its two questions. Moonlight opens and closes by itself: it and the PC get to know each other.
2. Type `pc`.
3. Start a game for a minute. The picture from the PC's NVIDIA card is the one thing no virtual PC could show.

It is done when the PC's screen is on the laptop. Ctrl Alt Shift Q leaves it.

## Try it at home first

Type `pc` each time:

1. The PC sleeps.
2. The PC was shut down a minute ago.
3. The PC was shut down, its plug was out for ten minutes, and is in again.

If only the second fails, the board does not wake from off. If the third comes up without the settings from above, the coin battery on the board is empty: a CR2032.

## The words

| On the laptop | Does |
|---|---|
| `pc` | Wakes the PC if needed, asks for the PIN if needed, shows its screen |
| `pc shell` | A terminal on the PC. It goes through the Pi when Tailscale on the PC is what broke |
| `pc sleep`, `pc restart`, `pc off` | What they say |
| `pc setup` | Learns the PC and the Pi and pairs Moonlight, once, and again after either was installed anew |

## Good to know

- A PC that crashed starts again by itself after 10 seconds, one that froze after 3 to 6 minutes. It waits for your PIN then, and so does a PC whose power came back, also when you are home.
- After several wrong PINs the chip stops answering for a while. Type your spare passphrase instead, or leave the PC on at its question and wait. A restart does not help.
- Somebody at home needs the PC while you use it from away, or you forgot to leave: one press on its power button locks it and gives its own screens and keyboards back.
- Type the PIN from away only when the PC had a reason to start: you shut it down, or there was an update or a power cut. If it was only asleep and asks all the same, somebody may have carried it off.
- While the disk waits, the PC answers your laptop's key only, and can do nothing but take the PIN. That answer is locked to the way the PC starts: after `sudo seal on`, a change in the setup screen or a new chip, `pc` can't reach it until you typed the spare passphrase once at the PC and said yes at login. The rest it puts right by itself.
- Before a long trip: `sudo seal on`, or somebody alone with the PC and a stick could make it keep the PIN you type. And a new coin battery on the board, a CR2032: an empty one and a power cut together undo the settings, and then only somebody at home can start the PC.
- Leave updates of the kernel, the start menu and the firmware for when you are home. If the PC stops before Linux runs, nobody can see it from away.
- A lost laptop: remove it on [Tailscale's Machines page](https://login.tailscale.com/admin/machines) with your phone. Its key opens the PC as you, so its own disk lock is what protects it until then. At home, type `remote forget` on the PC: no laptop's key opens it any more, nor its start, nor the Pi. Until then the lost one also gets in from your own Wi-Fi.
- The Pi updates itself each day, and restarts at 04:30 when an update needs it.
- The Wi-Fi password is on the Pi's card, as in any computer without a disk lock. Keep the card, or erase it before giving it away.
- Something wrong with the Pi? Start again at Card. Nothing on it needs saving.

## What is in this folder

| File | Is |
|---|---|
| `user-data` | The whole setup, read by cloud-init on the Pi's first start |
| `network-config` | Its Wi-Fi |
| `meta-data` | A name for this card, new each time, so a rewritten card is set up again |
| `setup` | Fetches Tailscale and the updates; tries each minute until it has worked |
| `nftables.conf` | The firewall: SSH from home and from your own Tailscale devices, nothing else |
| `wake` | The one command the laptop may run there: wake the PC, and pass its PIN or a terminal on |
| `tailscale-key.b64` | Tailscale's public signing key, which its packages are checked against |

None of them holds an answer of yours; `scripts/pi.sh` puts those on the card only.
