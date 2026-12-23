# Daddu OS

**Custom Kali-Rolling Minimal Linux ISO** built for **smoothness, aesthetics, and security** on older hardware (tuned specifically for a **2011 MacBook Pro, 16 GB RAM, Intel HD 3000 / optional AMD dGPU**).

## Highlights
- **Eclipse Login Screen (`daddu-eclipse-greeter`)** — Obsidian black celestial eclipse with muted antique-gold rim light, subtle forest-green accents, `DADDU OS` top-left brand, tiny `VENI VIDI VICI` motto, 400 ms load dissolve (motion toggleable in Accessibility), real Linux PAM authentication with progress ring, restrained amber failure outline (no shake/sound), conditional fingerprint detection (only shown when hardware + `pam_fprintd` exist), session/language/accessibility & power panels, and seamless transition into the same `eclipse.png` desktop wallpaper.
- **Smoothness & Speed** — Lightweight XFCE + `zRAM` (`zstd`, 25%), `zstd` SquashFS, tuned `mbpfan` / `tlp` / `thermald`, Intel HD 3000-tuned Picom (blur off by default), and a 1-click **Turbo Mode**.
- **Easy Disk Partitioning & Installer** — `gparted`, `gnome-disk-utility`, Mac/Linux filesystem tools (`hfsprogs`, `dosfstools`, `e2fsprogs`, `ntfs-3g`, `exfatprogs`, `btrfs-progs`, `gdisk`, `efibootmgr`), and **Calamares (`Install Daddu OS`)** right on the live desktop.
- **Full Wireless & MacBook Pro 2011 Drivers** — Broadcom BCM4331 `b43` firmware baked in offline (no conflicting `broadcom-sta-dkms`), plus `firmware-brcm80211`, `firmware-iwlwifi`, `firmware-atheros`, `firmware-realtek`, `firmware-mediatek`, `firmware-amd-graphics`, `iw`/`rfkill`/`wireless-regdb`, Bluetooth (`bluez`/`blueman`/`bluez-firmware`), and audio.
- **Wireless File Sharing (AirDrop Alternatives)** — `avahi-daemon` (mDNS) + `kdeconnect` + resilient GitHub `.deb` install of **RQuickShare** (native Android Quick Share) and **LocalSend** (cross-platform iPhone/Mac/Android/Linux AirDrop equivalent).
- **Curated Kali Core Security Toolkit** — `nmap`, `wireshark`, `gobuster`, `ffuf`, `sqlmap`, `aircrack-ng`, `wifite`, `hcxdumptool`, `bettercap`, `john`, `hashcat`, `hydra`, `metasploit-framework`, `radare2`, `gdb`, `binwalk`, `libimage-exiftool-perl`, etc., plus `daddu-tools` for heavy extras.

## Build on macOS (Colima + Rosetta 2)
```bash
./scripts/build-docker.sh
```
Output: `dist/daddu-os-1.0-amd64.iso` + `dist/daddu-os-1.0-amd64.iso.sha256` + `dist/build.log`.

## Build Natively on Ubuntu / 2011 MacBook Pro
```bash
sudo ./scripts/build-iso.sh
```

## Flash to USB & Boot on a 2011 MacBook Pro
1. Plug in an **8 GB+** USB flash drive and run:
   ```bash
   ./scripts/flash-usb.sh dist/daddu-os-1.0-amd64.iso
   ```
2. Hold **Option (⌥ / Alt)** at startup and pick **EFI Boot**.
3. If your 15"/17" 2011 MacBook Pro has a failing/hot AMD Radeon GPU, pick **Daddu OS Live (MacBook Pro 2011 Safe Graphics — Intel Only)**.

## Built-in Commands
- `daddu-studio` (or `neon-studio`) — Switch **Eclipse**, **Cyber Neon**, **Stealth macOS**, **Matrix Phosphor**, **Turbo**, blur, and **MacBook Command ↔ Ctrl** swap.
- `daddu-tools` (or `neon-tools`) — Install optional bundles (`web-pro`, `rev-eng`, `wireless-pro`, `ad-pentest`, `sharing`, `kali-top10`).
- `daddu-eclipse-greeter --preview` — Preview the Eclipse login screen safely in a window (preview password: `daddu`).

## Validate Locally
```bash
./scripts/validate.sh
```
