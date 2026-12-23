# NeonOS

**Custom Kali-Rolling Minimal Linux ISO** engineered to deliver all three goals at once on older hardware (tuned specifically for a **2011 MacBook Pro, 16 GB RAM, Intel HD 3000 / optional AMD dGPU**):

1. **Smoothness & Speed** — Lightweight XFCE + `zRAM` (`zstd`, 25%), `zstd` SquashFS, tuned `mbpfan` / `tlp` / `thermald`, Intel HD 3000-tuned Picom (blur off by default), and a 1-click **Turbo Mode** that disables compositing entirely.
2. **Cyber / Hacker Neon + Clean macOS Aesthetics** — Frosted obsidian top bar with live CPU temp / RAM / IP-VPN telemetry, floating `NeonGlass` **Plank dock**, left-aligned macOS neon traffic-light window buttons (`NeonMac` XFWM4 theme), centered **Rofi Spotlight** launcher (`Super+Space` / `Alt+Space`), **Zsh + Starship**, and 3 custom 1080p wallpapers.
3. **Kali-Grade Security Toolkit** — Lean curated Kali core suite pre-installed (`nmap`, `wireshark`, `gobuster`, `ffuf`, `sqlmap`, `aircrack-ng`, `wifite`, `hcxdumptool`, `bettercap`, `john`, `hashcat`, `hydra`, `metasploit-framework`, `radare2`, `gdb`, `binwalk`, etc.), plus `neon-tools` to pull heavy suites on demand.

---

## Quick Start: Build on Your 2011 MacBook Pro (Ubuntu)

The fastest way to build the ISO is natively on your Ubuntu MacBook Pro (`x86_64`, no emulation overhead). Make sure you have **~20–25 GB free disk space**.

```bash
git clone <this-repo-or-copy-folder> neon-os
cd neon-os
sudo ./scripts/build-iso.sh
```

Output ISO and checksum appear in `dist/neon-os-1.0-amd64.iso` and `dist/neon-os-1.0-amd64.iso.sha256`.

> `scripts/build-iso.sh` automatically handles Ubuntu-host `kali-rolling` compatibility (missing `debootstrap/scripts/kali-rolling` symlink and Kali archive keyring).

---

## Alternative: Build on macOS (via OrbStack / Docker)

Install [OrbStack](https://orbstack.dev/) (`brew install --cask orbstack`) or Docker Desktop, then run:

```bash
./scripts/build-docker.sh
```

---

## Flash to USB & Boot on a 2011 MacBook Pro

1. Plug in an **8 GB+** USB flash drive and run:
   ```bash
   ./scripts/flash-usb.sh dist/neon-os-1.0-amd64.iso
   ```
2. Power on the MacBook Pro while holding **Option (⌥ / Alt)**.
3. Select **EFI Boot**.
4. At the NeonOS GRUB menu:
   - **NeonOS Live (Cyber Neon)** — default boot.
   - **NeonOS Live (MacBook Pro 2011 Safe Graphics — Intel Only)** — use this if your 15"/17" 2011 MacBook Pro has a failing/hot AMD Radeon GPU (`radeon.modeset=0 i915.lvds_channel_mode=2`).
   - **NeonOS Live (USB Persistence)** — boots with a persistent overlay if your USB has a `persistence` ext4 partition.
   - **NeonOS Live (Safe Mode / nomodeset)** — emergency fallback.

Default live user/hostname: `neon` (desktop auto-logins in Live mode; shell is `zsh`).

---

## Built-in Tools

### `neon-studio` — Appearance & Performance Switcher (GUI + CLI)
Launch from the dock, menu, or `Super+Shift+A` — or script it from the terminal:

```bash
neon-studio --preset cyber-neon        # Electric cyan/magenta + rounded corners
neon-studio --preset stealth-macos     # Calm midnight slate + ice blue
neon-studio --preset matrix-phosphor   # Carbon black + phosphor emerald
neon-studio --preset turbo             # Disables compositor for max speed/battery
neon-studio --cmd-swap on              # Swap Left Command ⌘ ↔ Ctrl for Mac keyboards
neon-studio --blur on                  # Enable dual-kawase blur (heavier on HD 3000)
neon-studio --status                   # Show current settings as JSON
```

### `neon-tools` — Install Optional Heavy Security Suites

```bash
neon-tools list
neon-tools install web-pro       # Burp Suite, OWASP ZAP, feroxbuster, wpscan, mitmproxy
neon-tools install rev-eng       # Ghidra, radare2, gdb, binwalk, foremost
neon-tools install wireless-pro  # kismet, wifite, hcxdumptool, hcxtools, bettercap, reaver
neon-tools install ad-pentest    # netexec, evil-winrm, responder, enum4linux-ng, impacket
neon-tools install kali-top10    # kali-tools-top10 metapackage
```

### Keyboard Shortcuts
| Shortcut | Action |
|---|---|
| `Super+Space` / `Alt+Space` | Rofi Spotlight launcher |
| `Super+Return` / `Ctrl+Alt+T` | Terminal (Alacritty / XFCE Terminal) |
| `Super+Shift+A` | NeonOS Studio |
| `Super+E` | File Manager (Thunar) |
| `Super+L` | Lock Screen |

---

## Validation (Runs on macOS or Linux)

```bash
./scripts/validate.sh
```
Checks bash syntax across all scripts and chroot hooks, Python syntax, executable bits, wallpapers, XFWM4 theme files, XFCE XML validity, and runs the `unittest` suite.

> **Legal note:** Only use included security tools on networks and systems you own or have explicit written authorization to test.
