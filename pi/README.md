# The Pi that wakes the PC

A Raspberry Pi Zero 2 W, always on at home. From anywhere, `ssh pi wake` on the laptop wakes the sleeping PC and says when it is on.

You need the Pi, its power supply, a microSD card of 8 GB or more, the PC on a network cable, and Tailscale on the laptop (`rebuild --only 35-tailnet`).

## Keys

1. On the laptop, open a terminal and type `ssh-keygen -t ed25519`.
2. Copy the new file that ends in `.pub` to the PC. It is in the hidden folder `.ssh`, and it is not secret.
3. On the PC, type `ssh-keygen -t ed25519` too, unless you have a key there already.

The PC's key can do everything on the Pi. The laptop's key can only wake the PC, so a lost laptop opens nothing at home.

## Card

1. On the PC, type `sudo pacman -S --needed rpi-imager`, then open Raspberry Pi Imager.
2. Choose Raspberry Pi Zero 2 W.
3. Choose Raspberry Pi OS (other), then Raspberry Pi OS Lite (64-bit).
4. Choose the card.
5. Skip the customisation, and write.
6. Pull the card out and put it back in.
7. Open `bootfs` in the file manager.
8. Type `bash ~/rebuild/scripts/pi.sh write /run/media/$USER/bootfs` and answer its questions.
9. Eject the card.

## Pi

1. Put the card in the Pi and plug it in.
2. Wait ten minutes. It sets itself up and restarts once.
3. Open your router's page and find `pi` in its list of devices, with its address.
4. On the PC, type `ssh pi@` followed by that address, and answer `yes`.
5. Type `sudo tailscale up`. If it says "command not found", wait five minutes more.
6. Open the link it shows, and approve the Pi.
7. On [Tailscale's Machines page](https://login.tailscale.com/admin/machines), open the menu beside `pi` and choose Disable key expiry. Without this the Pi drops off after 180 days.

## Laptop

1. Open the file `config` in the hidden folder `.ssh`, or make it, and add:

   ```
   Host pi
       User pi
       ProxyCommand tailscale nc %h %p
   ```

2. Put the PC to sleep.
3. Type `ssh pi wake`.

It is done when it says "The PC is on."

## Good to know

- It wakes a sleeping PC, not one that is switched off: starting from off stops at the PIN, which can't be typed from away.
- The installer lets the PC's network card be woken. A PC installed before 23 December 2026 needs `rebuild --only 50-bkp-net` once, then a restart.
- If the PC does not wake, look in its BIOS under APM Configuration: ErP Ready has to be disabled.
- The Pi updates itself each day, and restarts at 04:30 when an update needs it.
- The Wi-Fi password is on the card, as in any computer without a disk lock. Keep the card, or erase it before giving it away.
- Something wrong? Start again at Card. Nothing on the Pi needs saving.

## What is in this folder

| File | Is |
|---|---|
| `user-data` | The whole setup, read by cloud-init on the Pi's first start |
| `network-config` | Its Wi-Fi |
| `meta-data` | A name for this card, new each time, so a rewritten card is set up again |
| `setup` | Fetches Tailscale and the updates; tries each minute until it has worked |
| `nftables.conf` | The firewall: SSH from home and from your own Tailscale devices, nothing else |
| `wake` | The wake command |
| `tailscale-key.b64` | Tailscale's public signing key, which its packages are checked against |

None of them holds an answer of yours; `scripts/pi.sh` puts those on the card only.
