#!/usr/bin/env python3
"""
Render 1:1 animated demo video (docs/media/demo.mp4) and GitHub README GIF
(docs/images/demo.gif) directly from the live interactive macOS simulator in
docs/index.html using Playwright + FFmpeg.
"""

from __future__ import annotations

import math
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parent.parent
DOCS_INDEX = ROOT / "docs" / "index.html"
OUT_MP4 = ROOT / "docs" / "media" / "demo.mp4"
OUT_GIF = ROOT / "docs" / "images" / "demo.gif"

FPS = 24
DURATION_SEC = 9.5
TOTAL_FRAMES = int(round(FPS * DURATION_SEC))
VIEWPORT_W = 1200
VIEWPORT_H = 600


def ease_in_out_cubic(u: float) -> float:
    u = max(0.0, min(1.0, u))
    if u < 0.5:
        return 4.0 * u * u * u
    return 1.0 - math.pow(-2.0 * u + 2.0, 3) / 2.0


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def render() -> None:
    OUT_MP4.parent.mkdir(parents=True, exist_ok=True)
    OUT_GIF.parent.mkdir(parents=True, exist_ok=True)

    tmp_dir = Path(tempfile.mkdtemp(prefix="glowline-demo-frames-"))
    print(f"Rendering {TOTAL_FRAMES} frames at {FPS} fps into {tmp_dir} ...")

    try:
        with sync_playwright() as p:
            browser = p.chromium.launch(
                headless=True,
                channel="chrome",
                args=["--disable-gpu-sandbox", "--hide-scrollbars"],
            )
            context = browser.new_context(
                viewport={"width": VIEWPORT_W, "height": VIEWPORT_H},
                device_scale_factor=2,
            )
            page = context.new_page()
            url = f"file://{DOCS_INDEX}?record=1"
            page.goto(url, wait_until="networkidle")
            page.wait_for_timeout(250)

            # Initialize demo starting state: Comets strip, 1.5 L water so +500ml hits 2.0 L goal
            page.evaluate(
                """() => {
                    window.GlowlineSim.setEffect('comets');
                    window.GlowlineSim.setTheme('cyberpunk');
                    window.GlowlineSim.setAppearance('dark');
                    window.GlowlineSim.setWaterMl(1500);
                    window.GlowlineSim.setTime(0);
                    window.GlowlineSim.setCursor(640, 360, false);
                }"""
            )
            page.wait_for_timeout(120)

            # Measure exact element target coordinates
            pos_water = page.evaluate("() => window.GlowlineSim.getTargetCenter('#pill-water')")
            pos_steps = page.evaluate("() => window.GlowlineSim.getTargetCenter('#pill-steps')")
            pos_vpn = page.evaluate("() => window.GlowlineSim.getTargetCenter('#pill-vpn')")

            # Briefly open water popover and wait for transition settle to measure the 0.5 L bottle button
            page.evaluate("() => window.GlowlineSim.openPopover('water')")
            page.wait_for_timeout(420)
            pos_bottle = page.evaluate("() => window.GlowlineSim.getTargetCenter('[data-water-ml=\"500\"]')")
            page.evaluate("() => window.GlowlineSim.closePopover()")
            page.wait_for_timeout(260)

            start_pos = {"x": 660.0, "y": 380.0}

            # State flags so each scripted event triggers exactly once
            fired = {
                "click_water": False,
                "effect_aurora": False,
                "click_bottle": False,
                "click_steps": False,
                "click_vpn": False,
            }

            for frame_idx in range(TOTAL_FRAMES):
                t = frame_idx / FPS

                # Cursor choreography
                cx, cy, visible = start_pos["x"], start_pos["y"], False

                if 0.65 <= t < 1.35:
                    visible = True
                    u = ease_in_out_cubic((t - 0.65) / 0.70)
                    cx = lerp(start_pos["x"], pos_water["x"], u)
                    cy = lerp(start_pos["y"], pos_water["y"], u)
                elif 1.35 <= t < 2.05:
                    visible = True
                    cx, cy = pos_water["x"], pos_water["y"]
                    if not fired["click_water"]:
                        fired["click_water"] = True
                        page.evaluate(
                            """() => {
                                window.GlowlineSim.pulseCursor();
                                window.GlowlineSim.openPopover('water');
                            }"""
                        )
                elif 2.05 <= t < 2.75:
                    visible = True
                    if not fired["effect_aurora"]:
                        fired["effect_aurora"] = True
                        page.evaluate("() => window.GlowlineSim.setEffect('aurora')")
                    u = ease_in_out_cubic((t - 2.05) / 0.70)
                    cx = lerp(pos_water["x"], pos_bottle["x"], u)
                    cy = lerp(pos_water["y"], pos_bottle["y"], u)
                elif 2.75 <= t < 4.45:
                    visible = True
                    cx, cy = pos_bottle["x"], pos_bottle["y"]
                    if not fired["click_bottle"]:
                        fired["click_bottle"] = True
                        page.evaluate(
                            """() => {
                                window.GlowlineSim.pulseCursor();
                                window.GlowlineSim.logWater(500);
                            }"""
                        )
                elif 4.45 <= t < 5.15:
                    visible = True
                    u = ease_in_out_cubic((t - 4.45) / 0.70)
                    cx = lerp(pos_bottle["x"], pos_steps["x"], u)
                    cy = lerp(pos_bottle["y"], pos_steps["y"], u)
                elif 5.15 <= t < 6.85:
                    visible = True
                    cx, cy = pos_steps["x"], pos_steps["y"]
                    if not fired["click_steps"]:
                        fired["click_steps"] = True
                        page.evaluate(
                            """() => {
                                window.GlowlineSim.pulseCursor();
                                window.GlowlineSim.openPopover('steps');
                            }"""
                        )
                elif 6.85 <= t < 7.55:
                    visible = True
                    u = ease_in_out_cubic((t - 6.85) / 0.70)
                    cx = lerp(pos_steps["x"], pos_vpn["x"], u)
                    cy = lerp(pos_steps["y"], pos_vpn["y"], u)
                elif t >= 7.55:
                    visible = True
                    cx, cy = pos_vpn["x"], pos_vpn["y"]
                    if not fired["click_vpn"]:
                        fired["click_vpn"] = True
                        page.evaluate(
                            """() => {
                                window.GlowlineSim.pulseCursor();
                                window.GlowlineSim.openPopover('vpn');
                            }"""
                        )

                # Advance deterministic animation clock & cursor
                page.evaluate(
                    "([sec, x, y, vis]) => { window.GlowlineSim.setTime(sec); window.GlowlineSim.setCursor(x, y, vis); }",
                    [t, cx, cy, visible],
                )
                # Tiny tick for CSS transitions to settle nicely across frames
                page.wait_for_timeout(16)

                frame_path = tmp_dir / f"frame_{frame_idx:04d}.png"
                page.screenshot(path=str(frame_path))

            browser.close()

        # Encode crisp web-optimized H.264 MP4 (downscaled 2x->1x via Lanczos)
        print("Encoding docs/media/demo.mp4 ...")
        subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-framerate",
                str(FPS),
                "-i",
                str(tmp_dir / "frame_%04d.png"),
                "-vf",
                f"scale={VIEWPORT_W}:{VIEWPORT_H}:flags=lanczos",
                "-c:v",
                "libx264",
                "-pix_fmt",
                "yuv420p",
                "-crf",
                "19",
                "-preset",
                "slow",
                "-movflags",
                "+faststart",
                str(OUT_MP4),
            ],
            check=True,
        )

        # Encode high-quality 2-pass palettegen GIF (960px wide, 15fps, < 4 MB)
        print("Encoding docs/images/demo.gif ...")
        palette = tmp_dir / "palette.png"
        vf_base = "fps=15,scale=960:-2:flags=lanczos"
        subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-framerate",
                str(FPS),
                "-i",
                str(tmp_dir / "frame_%04d.png"),
                "-vf",
                f"{vf_base},palettegen=max_colors=192:stats_mode=diff",
                str(palette),
            ],
            check=True,
        )
        subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-framerate",
                str(FPS),
                "-i",
                str(tmp_dir / "frame_%04d.png"),
                "-i",
                str(palette),
                "-lavfi",
                f"{vf_base}[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=3:diff_mode=rectangle",
                str(OUT_GIF),
            ],
            check=True,
        )

        # Save a few verification keyframes into /tmp for visual inspection if requested
        if os.environ.get("KEEP_KEYFRAMES_DIR"):
            kf_dir = Path(os.environ["KEEP_KEYFRAMES_DIR"])
            kf_dir.mkdir(parents=True, exist_ok=True)
            for idx in (10, 42, 76, 138, 198):
                src = tmp_dir / f"frame_{idx:04d}.png"
                if src.exists():
                    shutil.copy2(src, kf_dir / f"keyframe_{idx:04d}.png")

        mp4_kb = OUT_MP4.stat().st_size / 1024
        gif_kb = OUT_GIF.stat().st_size / 1024
        print(f"Done! demo.mp4 = {mp4_kb:.1f} KB, demo.gif = {gif_kb:.1f} KB")
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)


if __name__ == "__main__":
    render()
