# Dream OS

One person's Arch Linux PC, written down as scripts so it can be rebuilt from nothing: the same system, the same desktop, every time.

- Encrypted system disk that unlocks with the PC's security chip and a PIN, btrfs with rewind points in the Limine boot menu, and backups
- Hyprland with HyDE, on an NVIDIA card, with Steam and gamescope for games
- Mullvad VPN, a firewall, and OpenSnitch to see and control what connects where
- Virtual machines (KVM), self-hosted services in Docker, Sunshine for remote play, and a health report

It wipes the disks it installs to. Read it and borrow from it; try it in a virtual machine before anything else.


## Status

Work in progress, not yet run on real hardware.

Slice 1, from the Arch ISO to the first boot, passed in a virtual machine on 29 November 2026. Groundwork (time limits, a pinned HyDE release, automatic checks, tests) is nearly done. Slice 2, disk and boot, is next.

Every decision, with its reason, and the build order are in `plan.html`; download it and open it in a browser.


## Try it in a virtual machine

```bash
bash scripts/vm-test.sh run
```

This builds a throwaway virtual machine with blank disks, installs everything hands off, runs every stage, and prints a report of what works. It needs an Arch install ISO and no root. [TESTING.md](TESTING.md) has the details, and how to look around inside afterwards.


## Install for real

Not yet. The real install comes after a release candidate has passed in a virtual machine, and it will be tagged `v1.0.0`. It starts from the Arch ISO with `scripts/iso.sh`, which asks which disks to use and erases the system disk; the data disk is erased too, unless you choose to keep it.


## What this repo never holds

- passwords, keys or tokens
- serial numbers, MAC or IP addresses, or disk IDs
- browser data or shell history

gitleaks checks each commit before it is made, and the whole history on GitHub after every push; GitHub's push protection is on too.

The one exception is by design: the virtual machine test needs answers for the questions an install asks (a PIN and passwords). They are fixed test values in `scripts/vm-answers.conf`, with the same defaults in `scripts/00-lib.sh`, and hands-off mode stops if it is not inside a virtual machine.


## What is where

| Where | Holds |
|---|---|
| `scripts/` | The install: `iso.sh` from the Arch ISO, then `run.sh` and the numbered stages; `verify.sh` for the report; `vm-test.sh` for the virtual machine test |
| `configs/` | Settings the stages copy in, and pinned versions (`versions.conf`) |
| `stacks/` | Self-hosted services, as Docker Compose files |
| `tests/` | Tests for the helpers every stage uses (bats) |
| `shell/` | A draft desktop shell, not part of the install |
| `mockups/` | Look and feel mockups |
| `plan.html` | The plan: decisions, build order, test ladder |
| `STATE.md` | A snapshot of the PC as it was on 10 November 2026 |


## Checks

Before each commit: ShellCheck for script mistakes, gitleaks for secrets, and the helper tests when the library or the tests change. GitHub runs the same checks after every push. To turn them on in your copy:

```bash
sudo pacman -S --needed pre-commit shellcheck gitleaks bats
pre-commit install
```


## Changes and versions

[CHANGELOG.md](CHANGELOG.md) lists what changed, newest first. A tag marks the end of each slice: `slice-2`, `slice-3`, then `v1.0.0-rc1` for the release candidate and `v1.0.0` on install day.
