#!/usr/bin/env python3
"""
Render 30fps Retina 1:1 showcase videos and GitHub README GIF directly from the
live interactive macOS simulator in docs/index.html using Playwright + FFmpeg:
  1. docs/media/demo.mp4          (12.0s Full Tour: Water + Goal Burst + Focus + Steps + VPN)
  2. docs/media/demo-agents.mp4   (8.5s AI Agents & GodTerm Approvals right from the menu bar)
  3. docs/media/demo-themes.mp4   (8.0s Strip Effects, Themes & Dark/Light Appearance)
  4. docs/images/demo.gif         (15fps crisp 2-pass palettegen GIF of the Full Tour)
"""

from __future__ import annotations

import math
import shutil
import subprocess
import tempfile
from pathlib import Path

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parent.parent
DOCS_INDEX = ROOT / "docs" / "index.html"
MEDIA_DIR = ROOT / "docs" / "media"
IMG_DIR = ROOT / "docs" / "images"

FPS = 30
VIEWPORT_W = 1200
VIEWPORT_H = 600


def ease(u: float) -> float:
    u = max(0.0, min(1.0, u))
    return 4 * u * u * u if u < 0.5 else 1 - math.pow(-2 * u + 2, 3) / 2


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def encode_mp4(frames_dir: Path, out_mp4: Path, fps: int = FPS) -> None:
    subprocess.run(
        [
            "ffmpeg",
            "-y",
            "-loglevel",
            "error",
            "-framerate",
            str(fps),
            "-i",
            str(frames_dir / "frame_%04d.png"),
            "-vf",
            f"scale={VIEWPORT_W}:{VIEWPORT_H}:flags=lanczos",
            "-c:v",
            "libx264",
            "-pix_fmt",
            "yuv420p",
            "-crf",
            "17",
            "-preset",
            "slow",
            "-movflags",
            "+faststart",
            str(out_mp4),
        ],
        check=True,
    )


def encode_gif(frames_dir: Path, out_gif: Path, fps: int = FPS) -> None:
    palette = frames_dir / "palette.png"
    vf_base = "fps=15,scale=960:-2:flags=lanczos"
    subprocess.run(
        [
            "ffmpeg",
            "-y",
            "-loglevel",
            "error",
            "-framerate",
            str(fps),
            "-i",
            str(frames_dir / "frame_%04d.png"),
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
            "-loglevel",
            "error",
            "-framerate",
            str(fps),
            "-i",
            str(frames_dir / "frame_%04d.png"),
            "-i",
            str(palette),
            "-lavfi",
            f"{vf_base}[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=3:diff_mode=rectangle",
            str(out_gif),
        ],
        check=True,
    )


def fresh_page(context):
    page = context.new_page()
    page.goto(f"file://{DOCS_INDEX}?record=1", wait_until="networkidle")
    page.wait_for_timeout(220)
    return page


def render_overview(context, tmp_root: Path) -> None:
    frames = tmp_root / "overview"
    frames.mkdir(parents=True, exist_ok=True)
    duration = 12.0
    total = int(round(FPS * duration))
    print(f"[1/3] Rendering Full Tour ({total} frames @ {FPS}fps)...")

    page = fresh_page(context)
    page.evaluate(
        """() => {
            window.GlowlineSim.setEffect('comets');
            window.GlowlineSim.setTheme('cyberpunk');
            window.GlowlineSim.setAppearance('dark');
            window.GlowlineSim.setAgentMode('passing');
            window.GlowlineSim.setWaterMl(1500);
            window.GlowlineSim.setTime(0);
            window.GlowlineSim.setCursor(640, 360, false);
        }"""
    )
    page.wait_for_timeout(120)

    p_water = page.evaluate("() => window.GlowlineSim.getTargetCenter('#pill-water')")
    p_focus = page.evaluate("() => window.GlowlineSim.getTargetCenter('#pill-focus')")
    p_steps = page.evaluate("() => window.GlowlineSim.getTargetCenter('#pill-steps')")
    p_vpn = page.evaluate("() => window.GlowlineSim.getTargetCenter('#pill-vpn')")

    page.evaluate("() => window.GlowlineSim.openPopover('water')")
    page.wait_for_timeout(320)
    p_bottle = page.evaluate("() => window.GlowlineSim.getTargetCenter('[data-water-ml=\"500\"]')")
    page.evaluate("() => window.GlowlineSim.closePopover()")
    page.wait_for_timeout(200)

    start = {"x": 640.0, "y": 360.0}
    fired = {k: False for k in ("water", "aurora", "bottle", "focus", "steps", "vpn")}

    for i in range(total):
        t = i / FPS
        cx, cy, vis = start["x"], start["y"], False

        if 0.55 <= t < 1.25:
            vis = True
            u = ease((t - 0.55) / 0.70)
            cx, cy = lerp(start["x"], p_water["x"], u), lerp(start["y"], p_water["y"], u)
        elif 1.25 <= t < 1.95:
            vis, cx, cy = True, p_water["x"], p_water["y"]
            if not fired["water"]:
                fired["water"] = True
                page.evaluate("() => { window.GlowlineSim.pulseCursor(); window.GlowlineSim.openPopover('water'); }")
        elif 1.95 <= t < 2.65:
            vis = True
            if not fired["aurora"]:
                fired["aurora"] = True
                page.evaluate("() => window.GlowlineSim.setEffect('aurora')")
            u = ease((t - 1.95) / 0.70)
            cx, cy = lerp(p_water["x"], p_bottle["x"], u), lerp(p_water["y"], p_bottle["y"], u)
        elif 2.65 <= t < 4.55:
            vis, cx, cy = True, p_bottle["x"], p_bottle["y"]
            if not fired["bottle"]:
                fired["bottle"] = True
                page.evaluate("() => { window.GlowlineSim.pulseCursor(); window.GlowlineSim.logWater(500); }")
        elif 4.55 <= t < 5.30:
            vis = True
            u = ease((t - 4.55) / 0.75)
            cx, cy = lerp(p_bottle["x"], p_focus["x"], u), lerp(p_bottle["y"], p_focus["y"], u)
        elif 5.30 <= t < 7.15:
            vis, cx, cy = True, p_focus["x"], p_focus["y"]
            if not fired["focus"]:
                fired["focus"] = True
                page.evaluate("() => { window.GlowlineSim.pulseCursor(); window.GlowlineSim.openPopover('focus'); }")
        elif 7.15 <= t < 7.90:
            vis = True
            u = ease((t - 7.15) / 0.75)
            cx, cy = lerp(p_focus["x"], p_steps["x"], u), lerp(p_focus["y"], p_steps["y"], u)
        elif 7.90 <= t < 9.75:
            vis, cx, cy = True, p_steps["x"], p_steps["y"]
            if not fired["steps"]:
                fired["steps"] = True
                page.evaluate("() => { window.GlowlineSim.pulseCursor(); window.GlowlineSim.openPopover('steps'); }")
        elif 9.75 <= t < 10.45:
            vis = True
            u = ease((t - 9.75) / 0.70)
            cx, cy = lerp(p_steps["x"], p_vpn["x"], u), lerp(p_steps["y"], p_vpn["y"], u)
        elif t >= 10.45:
            vis, cx, cy = True, p_vpn["x"], p_vpn["y"]
            if not fired["vpn"]:
                fired["vpn"] = True
                page.evaluate("() => { window.GlowlineSim.pulseCursor(); window.GlowlineSim.openPopover('vpn'); }")

        page.evaluate(
            "([sec, x, y, v]) => { window.GlowlineSim.setTime(sec); window.GlowlineSim.setCursor(x, y, v); }",
            [t, cx, cy, vis],
        )
        page.wait_for_timeout(10)
        page.screenshot(path=str(frames / f"frame_{i:04d}.png"))

    page.close()
    encode_mp4(frames, MEDIA_DIR / "demo.mp4")
    encode_gif(frames, IMG_DIR / "demo.gif")


def render_agents(context, tmp_root: Path) -> None:
    frames = tmp_root / "agents"
    frames.mkdir(parents=True, exist_ok=True)
    duration = 8.5
    total = int(round(FPS * duration))
    print(f"[2/3] Rendering AI Agents & Approvals ({total} frames @ {FPS}fps)...")

    page = fresh_page(context)
    page.evaluate(
        """() => {
            window.GlowlineSim.setEffect('comets');
            window.GlowlineSim.setTheme('cyberpunk');
            window.GlowlineSim.setAppearance('dark');
            window.GlowlineSim.setAgentMode('agent-needs');
            window.GlowlineSim.setEffect('pulse');
            window.GlowlineSim.setTime(0);
            window.GlowlineSim.setCursor(620, 340, false);
        }"""
    )
    page.wait_for_timeout(150)

    p_agent = page.evaluate("() => window.GlowlineSim.getTargetCenter('#pill-build')")
    page.evaluate("() => window.GlowlineSim.openPopover('build')")
    page.wait_for_timeout(320)
    p_approve = page.evaluate("() => window.GlowlineSim.getTargetCenter('#agent-approve-btn')")
    page.evaluate("() => window.GlowlineSim.closePopover()")
    page.wait_for_timeout(200)

    start = {"x": 620.0, "y": 340.0}
    fired = {"open": False, "approve": False, "close": False}

    for i in range(total):
        t = i / FPS
        cx, cy, vis = start["x"], start["y"], False

        if 0.70 <= t < 1.50:
            vis = True
            u = ease((t - 0.70) / 0.80)
            cx, cy = lerp(start["x"], p_agent["x"], u), lerp(start["y"], p_agent["y"], u)
        elif 1.50 <= t < 3.10:
            vis, cx, cy = True, p_agent["x"], p_agent["y"]
            if not fired["open"]:
                fired["open"] = True
                page.evaluate("() => { window.GlowlineSim.pulseCursor(); window.GlowlineSim.openPopover('build'); }")
        elif 3.10 <= t < 3.85:
            vis = True
            u = ease((t - 3.10) / 0.75)
            cx, cy = lerp(p_agent["x"], p_approve["x"], u), lerp(p_agent["y"], p_approve["y"], u)
        elif 3.85 <= t < 6.40:
            vis, cx, cy = True, p_approve["x"], p_approve["y"]
            if not fired["approve"]:
                fired["approve"] = True
                page.evaluate("() => { window.GlowlineSim.pulseCursor(); window.GlowlineSim.approveAgent(); }")
        elif t >= 6.40:
            vis = False
            if not fired["close"]:
                fired["close"] = True
                page.evaluate("() => window.GlowlineSim.closePopover()")

        page.evaluate(
            "([sec, x, y, v]) => { window.GlowlineSim.setTime(sec); window.GlowlineSim.setCursor(x, y, v); }",
            [t, cx, cy, vis],
        )
        page.wait_for_timeout(10)
        fp = frames / f"frame_{i:04d}.png"
        page.screenshot(path=str(fp))
        if i == int(2.5 * FPS):
            subprocess.run(
                ["ffmpeg", "-y", "-loglevel", "error", "-i", str(fp), "-vf", f"scale={VIEWPORT_W}:{VIEWPORT_H}:flags=lanczos", str(IMG_DIR / "demo-agents-poster.png")],
                check=True,
            )

    page.close()
    encode_mp4(frames, MEDIA_DIR / "demo-agents.mp4")


def render_themes(context, tmp_root: Path) -> None:
    frames = tmp_root / "themes"
    frames.mkdir(parents=True, exist_ok=True)
    duration = 8.0
    total = int(round(FPS * duration))
    print(f"[3/3] Rendering Themes & Strip Effects ({total} frames @ {FPS}fps)...")

    page = fresh_page(context)
    stages = [
        (0.0, "aurora", "cyberpunk", "dark"),
        (1.6, "comets", "cyberpunk", "dark"),
        (3.2, "waveform", "nord", "dark"),
        (4.8, "rainbow", "warm", "dark"),
        (6.4, "aurora", "cyberpunk", "light"),
    ]
    fired = [False] * len(stages)
    page.evaluate("() => { window.GlowlineSim.setAgentMode('passing'); window.GlowlineSim.setCursor(600, 300, false); }")

    for i in range(total):
        t = i / FPS
        for idx, (at, eff, theme, app) in enumerate(stages):
            if t >= at and not fired[idx]:
                fired[idx] = True
                page.evaluate(
                    "([e, th, ap]) => { window.GlowlineSim.setEffect(e); window.GlowlineSim.setTheme(th); window.GlowlineSim.setAppearance(ap); }",
                    [eff, theme, app],
                )
        page.evaluate("sec => window.GlowlineSim.setTime(sec)", t)
        page.wait_for_timeout(10)
        fp = frames / f"frame_{i:04d}.png"
        page.screenshot(path=str(fp))
        if i == int(1.0 * FPS):
            subprocess.run(
                ["ffmpeg", "-y", "-loglevel", "error", "-i", str(fp), "-vf", f"scale={VIEWPORT_W}:{VIEWPORT_H}:flags=lanczos", str(IMG_DIR / "demo-themes-poster.png")],
                check=True,
            )

    page.close()
    encode_mp4(frames, MEDIA_DIR / "demo-themes.mp4")


def render() -> None:
    MEDIA_DIR.mkdir(parents=True, exist_ok=True)
    IMG_DIR.mkdir(parents=True, exist_ok=True)
    tmp_root = Path(tempfile.mkdtemp(prefix="glowline-media-"))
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
            render_overview(context, tmp_root)
            render_agents(context, tmp_root)
            render_themes(context, tmp_root)
            browser.close()

        for pth in [
            MEDIA_DIR / "demo.mp4",
            MEDIA_DIR / "demo-agents.mp4",
            MEDIA_DIR / "demo-themes.mp4",
            IMG_DIR / "demo.gif",
        ]:
            print(f"  -> {pth.relative_to(ROOT)}: {pth.stat().st_size / 1024:.1f} KB")
    finally:
        shutil.rmtree(tmp_root, ignore_errors=True)


if __name__ == "__main__":
    render()
