#!/usr/bin/env python3
"""Unit tests for Daddu OS Studio, Eclipse greeter, wallpapers, and XFCE XML configs."""

from __future__ import annotations

import importlib.machinery
import importlib.util
import json
import struct
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
CHROOT = REPO_ROOT / "live-build" / "config" / "includes.chroot"
NEON_STUDIO_PATH = CHROOT / "usr" / "local" / "bin" / "neon-studio"
ECLIPSE_GREETER_PATH = CHROOT / "usr" / "local" / "bin" / "daddu-eclipse-greeter"
WALLPAPER_GEN_PATH = REPO_ROOT / "scripts" / "generate-wallpapers.py"
WALLPAPER_DIR = CHROOT / "usr" / "share" / "backgrounds" / "neon-os"


def _load_module(name: str, path: Path):
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    assert spec is not None
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


neon_studio = _load_module("neon_studio", NEON_STUDIO_PATH)
eclipse_greeter = _load_module("daddu_eclipse_greeter", ECLIPSE_GREETER_PATH)
wallpapers = _load_module("generate_wallpapers", WALLPAPER_GEN_PATH)


def _read_png_dimensions(path: Path) -> tuple[int, int]:
    data = path.read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", f"{path} is not a valid PNG"
    assert data[12:16] == b"IHDR", f"{path} missing IHDR chunk"
    width, height = struct.unpack(">II", data[16:24])
    return width, height


class TestNeonStudio(unittest.TestCase):
    def test_all_presets_write_valid_configs(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg = Path(tmp)
            self.assertIn("eclipse", neon_studio.PRESETS)
            for preset_name, preset in neon_studio.PRESETS.items():
                state = neon_studio.write_configs(cfg, preset_name=preset_name)
                self.assertEqual(state["preset"], preset_name)
                self.assertEqual(state["wallpaper"], preset["wallpaper"])
                self.assertEqual(state["picom_enabled"], preset["picom_enabled"])

                gtk_css = (cfg / "gtk-3.0" / "gtk.css").read_text(encoding="utf-8")
                self.assertIn(preset["accent"], gtk_css)
                self.assertIn(".xfce4-panel", gtk_css)

                picom_conf = (cfg / "picom" / "picom.conf").read_text(encoding="utf-8")
                self.assertIn(f"corner-radius = {preset['corner_radius']};", picom_conf)

                rofi_rasi = (cfg / "rofi" / "neon-spotlight.rasi").read_text(encoding="utf-8")
                self.assertIn(f"accent: {preset['accent']};", rofi_rasi)

                saved = json.loads((cfg / "neon-studio" / "state.json").read_text(encoding="utf-8"))
                self.assertEqual(saved["preset"], preset_name)

                turbo_flag = cfg / "neon-studio" / "picom-disabled"
                self.assertEqual(turbo_flag.exists(), not preset["picom_enabled"])

    def test_toggles_update_state_and_configs(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg = Path(tmp)
            neon_studio.write_configs(cfg, preset_name="eclipse")

            state = neon_studio.write_configs(
                cfg,
                picom_override=False,
                blur_override=True,
                cmd_swap_override=True,
            )
            self.assertFalse(state["picom_enabled"])
            self.assertTrue(state["blur"])
            self.assertTrue(state["cmd_swap"])
            self.assertTrue((cfg / "neon-studio" / "picom-disabled").exists())
            self.assertEqual((cfg / "neon-studio" / "cmd-swap").read_text().strip(), "on")
            self.assertIn("blur-background = true;", (cfg / "picom" / "picom.conf").read_text())

            state2 = neon_studio.write_configs(
                cfg,
                picom_override=True,
                blur_override=False,
                cmd_swap_override=False,
            )
            self.assertTrue(state2["picom_enabled"])
            self.assertFalse(state2["blur"])
            self.assertFalse(state2["cmd_swap"])
            self.assertFalse((cfg / "neon-studio" / "picom-disabled").exists())
            self.assertEqual((cfg / "neon-studio" / "cmd-swap").read_text().strip(), "off")
            self.assertIn("blur-background = false;", (cfg / "picom" / "picom.conf").read_text())

    def test_cli_dry_run_status(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            rc = neon_studio.main([
                "--config-dir", tmp,
                "--preset", "matrix-phosphor",
                "--cmd-swap", "on",
                "--dry-run",
            ])
            self.assertEqual(rc, 0)
            state = neon_studio.load_state(Path(tmp))
            self.assertEqual(state["preset"], "matrix-phosphor")
            self.assertTrue(state["cmd_swap"])


class TestEclipseGreeter(unittest.TestCase):
    def test_brand_and_motto(self) -> None:
        self.assertIn("D A D D U", eclipse_greeter.BRAND_TEXT)
        self.assertNotIn("ECLIPSE", eclipse_greeter.BRAND_TEXT.upper())
        self.assertIn("VENI", eclipse_greeter.MOTTO_TEXT.replace(" ", ""))
        self.assertIn("VICI", eclipse_greeter.MOTTO_TEXT.replace(" ", ""))

    def test_state_machine_and_motion_toggle(self) -> None:
        st = eclipse_greeter.GreeterState(initial_user="daddu", reduce_motion=False)
        self.assertEqual(st.fade_in_ms, 400)
        st.start_auth()
        self.assertEqual(st.auth_state, "authenticating")
        self.assertEqual(st.border_color_hex(), "#C8A15A")

        st.auth_failed()
        self.assertEqual(st.auth_state, "failure")
        self.assertTrue(st.clear_password_pending)
        self.assertEqual(st.border_color_hex(), "#D48A3B")
        self.assertIn("Incorrect password", st.error_message)

        st.reset_input_feedback()
        self.assertEqual(st.auth_state, "idle")
        self.assertEqual(st.error_message, "")

        st.auth_succeeded()
        self.assertEqual(st.auth_state, "success")

        st.set_reduce_motion(True)
        self.assertEqual(st.fade_in_ms, 0)
        self.assertEqual(st.controls_opacity, 1.0)
        self.assertEqual(st.eclipse_scale, 1.0)

    def test_fingerprint_gating_without_pam(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            pam = Path(tmp) / "lightdm"
            pam.write_text("# pam_fprintd.so commented out\nauth required pam_unix.so\n", encoding="utf-8")
            self.assertFalse(eclipse_greeter.detect_fingerprint_support(pam_paths=(pam,), run_probe=False))

    def test_css_generation(self) -> None:
        st = eclipse_greeter.GreeterState()
        css = eclipse_greeter.build_css(st)
        self.assertIn("#C8A15A", css)
        self.assertIn("#D48A3B", css)
        self.assertIn(".eclipse-password", css)
        self.assertIn(".eclipse-motto", css)


class TestWallpapers(unittest.TestCase):
    def test_generator_produces_valid_pngs(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            created = wallpapers.generate_all(Path(tmp), width=320, height=180)
            self.assertEqual(len(created), 4)
            for path in created:
                self.assertTrue(path.is_file())
                self.assertGreater(path.stat().st_size, 500)
                self.assertEqual(_read_png_dimensions(path), (320, 180))

    def test_repo_wallpapers_exist_at_1080p(self) -> None:
        for name in ("eclipse.png", "cyber-neon.png", "stealth-macos.png", "matrix-phosphor.png"):
            path = WALLPAPER_DIR / name
            self.assertTrue(path.is_file(), f"Missing wallpaper {path}")
            self.assertEqual(_read_png_dimensions(path), (1920, 1080))


class TestXfceXmlAndAssets(unittest.TestCase):
    def test_all_xfce_xml_files_parse(self) -> None:
        xml_dir = CHROOT / "etc" / "skel" / ".config" / "xfce4" / "xfconf" / "xfce-perchannel-xml"
        xml_files = sorted(xml_dir.glob("*.xml"))
        self.assertGreaterEqual(len(xml_files), 5)
        for path in xml_files:
            tree = ET.parse(path)
            self.assertEqual(tree.getroot().tag, "channel", f"Unexpected root tag in {path}")

    def test_theme_and_desktop_assets_exist(self) -> None:
        self.assertTrue((CHROOT / "usr/share/plank/themes/NeonGlass/dock.theme").is_file())
        self.assertTrue((CHROOT / "usr/share/themes/NeonMac/xfwm4/themerc").is_file())
        self.assertTrue((CHROOT / "usr/share/applications/neon-studio.desktop").is_file())
        self.assertTrue((CHROOT / "usr/share/applications/install-daddu-os.desktop").is_file())
        self.assertTrue((CHROOT / "etc/skel/Desktop/gparted.desktop").is_file())
        self.assertTrue((CHROOT / "etc/skel/Desktop/install-daddu-os.desktop").is_file())
        self.assertTrue((CHROOT / "usr/share/xgreeters/daddu-eclipse.desktop").is_file())
        self.assertTrue((CHROOT / "etc/lightdm/lightdm.conf.d/50-daddu-eclipse.conf").is_file())
        self.assertTrue((CHROOT / "etc/skel/.config/xfce4/panel/docklike-10.rc").is_file())
        self.assertTrue((CHROOT / "usr/share/calamares/helpers/calamares-bootloader-config").is_file())

    def test_audit_regressions_fixed(self) -> None:
        greeter_src = ECLIPSE_GREETER_PATH.read_text(encoding="utf-8")
        self.assertLess(
            greeter_src.index('pending_secret["value"] = password'),
            greeter_src.index("greeter_backend.authenticate("),
            "pending_secret must be set before authenticate() to prevent PAM race",
        )
        toggle_src = (CHROOT / "usr/local/bin/daddu-quickshare-toggle").read_text(encoding="utf-8")
        self.assertIn("/opt/localsend_app/localsend_app", toggle_src)
        dock_rc = (CHROOT / "etc/skel/.config/xfce4/panel/docklike-10.rc").read_text(encoding="utf-8")
        self.assertIn("/usr/share/applications/firefox-esr.desktop", dock_rc)
        self.assertIn("/usr/share/applications/gparted.desktop", dock_rc)
        bl_src = (CHROOT / "usr/share/calamares/helpers/calamares-bootloader-config").read_text(encoding="utf-8")
        self.assertIn("grub-efi-amd64-bin", bl_src)
        self.assertIn("radeon.modeset=0", bl_src)
        self.assertIn('mkdir -p "$CHROOT/boot/grub"', bl_src)
        sf_src = (CHROOT / "usr/share/calamares/helpers/calamares-sources-final").read_text(encoding="utf-8")
        self.assertIn("kali-rolling", sf_src)
        self.assertNotIn("deb.debian.org", sf_src)
        pkg_conf = (CHROOT / "etc/calamares/modules/packages.conf").read_text(encoding="utf-8")
        self.assertNotIn("live-task-localisation", pkg_conf)
        self.assertNotIn("live-task-recommended", pkg_conf)
        brand = (CHROOT / "etc/calamares/branding/debian/branding.desc").read_text(encoding="utf-8")
        self.assertIn("productName:         Daddu OS", brand)


if __name__ == "__main__":
    unittest.main()
