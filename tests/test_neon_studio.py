#!/usr/bin/env python3
"""Unit tests for NeonOS Studio, wallpaper generator, and XFCE XML configs."""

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
            neon_studio.write_configs(cfg, preset_name="cyber-neon")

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


class TestWallpapers(unittest.TestCase):
    def test_generator_produces_valid_pngs(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            created = wallpapers.generate_all(Path(tmp), width=320, height=180)
            self.assertEqual(len(created), 3)
            for path in created:
                self.assertTrue(path.is_file())
                self.assertGreater(path.stat().st_size, 500)
                self.assertEqual(_read_png_dimensions(path), (320, 180))

    def test_repo_wallpapers_exist_at_1080p(self) -> None:
        for name in ("cyber-neon.png", "stealth-macos.png", "matrix-phosphor.png"):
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


if __name__ == "__main__":
    unittest.main()
