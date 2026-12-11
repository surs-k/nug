# CLAUDE.md

Claude Code loads this file at the start of every session in this repo.

## Goal

Cam's dream Arch Linux system and desktop, fully reproducible from the install scripts in this repo.

## Files

| File | Holds | Status |
|---|---|---|
| `STATE.md` | What is on the machine now, plus drift from the scripts | Done 2026-11-10 |
| `SPEC.md` | What the finished system does and looks like, by layer | Older draft; decisions moved to `plan.html` 2026-11-29 |
| `plan.html` | Every decision with its reason, picture and sources; the build order in five slices, what works first and the desktop's looks last (reordered 2026-12-10); the finish line. Published as the Dream OS Plan artifact: https://claude.ai/artifact/J6nFUUXCQ3Y1FHLYA969aK | Done 2026-11-29 |

Cam's own picks, notes and questions are in the Dream OS Workbook artifact (https://claude.ai/artifact/JMMPSDyz3BYowPt1rDADip), database collection `answers`. If it and `plan.html` disagree, `plan.html` wins.

In `plan.html`, each decision is a `<details class="dec">` card inside its layer `<section>`; the build steps are in the sections `#slice-1` to `#slice-5`, each step with its script and its test. When a decision or step changes, edit `plan.html` and republish it to the same artifact.

`TESTING.md` says how to test the install in a virtual machine and how to read the verify report.

`shell/` is the Dream shell draft (Quickshell), not part of the install. `desktop add dream` installs it through `scripts/25-shell.sh`.

`scripts/snapshot.sh` regenerates `STATE.md`. It is read-only. It runs on the machine, by Cam or by Claude Code when Cam says to.

## Stages

| Stage | Model | Effort | Output |
|---|---|---|---|
| 1. Snapshot | Sonnet 5.5 | low | `STATE.md` (done) |
| 2. Dream spec | Fable 5.2 | medium | `plan.html` decisions (done 2026-11-29) |
| 3. Gap map | Fable 5.2 | high | `plan.html` build order (done 2026-11-29) |
| 4. Build | Sonnet 5.5 | medium | Scripts changed, one slice per session |

Build exception: Fable 5.2 at high effort when a test fails for an unclear reason.

**Current stage: 4. Build, slice 4: Internet, remote, local AI, in the test VM and on the Pi first.** The steps, scripts, tests and open points are on `plan.html`, Build order, Slice 4. Slice 1 (ISO to first boot) passed in the VM on 2026-11-29: `vm-test.sh run --first-boot`. Groundwork finished 2026-12-06. Slice 2 (Disk and Boot) passed in the VM on 2026-12-08, git tag `slice-2`. Slice 3 (System) done in the VM on 2026-12-11, git tag `slice-3`. Planning finished 2026-11-29. On 2026-12-10 Cam reordered the road: slice 4 adds laptop remote and local AI; slice 5, Desktop and looks, comes after install day.

Earlier history: on 2026-11-16 Cam asked for the whole OS as a testable installer, on branch `installer`: hands-off VM test (`scripts/vm-test.sh`), verify report (`rebuild verify`), and other desktops beside HyDE (`desktop`, stage `26-desktops`). Cam rejected the Dream shell draft as unpolished; it is off by default. Cam then asked to plan from scratch, one layer at a time, with pictures; that planning is `plan.html`.

## Stage rules

- Spec: one question per reply. Layers in order: base system, desktop look and feel, gaming, privacy and security, apps and self-hosting. Every wish is tagged must, nice, or never. Look-and-feel choices are shown as mockups: an HTML file in `mockups/` that Cam opens in a browser.
- Spec, how to ask: say what each piece is best for and ask whether Cam uses that, before assuming it stays. One small picture per piece; Cam answers in his own words. Base-level wishes only; skip detail Cam can shape later in use.
- Gap map: each entry names the change, the script it touches, and its test. Base layers first, looks last. Every drift item gets a verdict: keep (into scripts) or drop (off the machine).
- Build: one step of the current slice at a time, in order. Change the script, test it in the VM, tick it off on `plan.html`. Real PC steps only after the VM passes. System snapshot before each slice. A failed test stops the line.

## Working rules

- Never edit a file unless Cam says to.
- Never collect or store secrets, keys, tokens, serials, MAC or IP addresses, disk IDs, browser data, or shell history.
- Cam reads any generated file before it is shared or committed.
- When a step needs a different model or effort, name both together.
- Say "new session now" at each stage boundary, with the exact first message to paste.
- Update the Status column and "Current stage" line in this file when a stage finishes.

## Reply format

- Pictures over text: show it visually, and use words only to connect the pictures.
- Overview first; detail stays hidden until Cam says deeper.
- Prose blocks of two lines or fewer, a blank line between them. Blocks split with a `---` line. No step numbers, titles, or empty labels.
- One action per reply. Nothing Cam must remember from earlier.
- A choice: two options at most, one line each, with the one Claude would pick. Cam decides.
- Skip what Cam can see by looking. Add nothing he did not ask for.
- End on one thing to do and when it is done.
- Side question: short answer, then the open step again.
- Cam flags an issue: one line on what missed, then the fix. No apology.
- Stuck: one smallest step. Where: goal and step.

## Machine facts worth knowing early

- Hyprland on Wayland, HyDE configs, SDDM, limine boot, btrfs with snapper, LUKS root.
- Intel i7-9700K with UHD 630 plus NVIDIA RTX 3060 Ti on `nvidia-open-dkms`.
- Gaming: Steam, gamescope, mangohud, wine. Known pain point: issues while gaming.
- ASUS TUF Z390-PLUS GAMING (WI-FI) board, wired network. Two SSDs plus one HDD for backups.
- A Raspberry Pi Zero 2 W is planned as the always-on helper for remote access and waking the PC.
