#!/usr/bin/env python3
"""Render the stock Omarchy Matrix effect into a silent quarter-speed MP4."""

import argparse
from functools import lru_cache
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

try:
    from PIL import Image, ImageDraw, ImageFont
except ImportError:
    Image = ImageDraw = ImageFont = None


DEFAULT_BRANDING = Path.home() / ".config/omarchy/branding/screensaver.txt"
COLS, ROWS = 160, 45
CELL_WIDTH, CELL_HEIGHT = 12, 24
WIDTH, HEIGHT = COLS * CELL_WIDTH, ROWS * CELL_HEIGHT
CAPTURE_FPS, VIDEO_FPS = 120, 30
FRAME_START = f"\x1b8\x1b7\x1b[{ROWS}A".encode()
HIDE_CURSOR = b"\x1b[?25l"
FIRST_FRAME_SUFFIX = b"\n\x1b7"
STYLE = re.compile(r"\x1b\[([\d;]*)m")
FOREGROUND = (220, 220, 220)
BLACK = (0, 0, 0)


def capture_matrix(branding, capture):
    # Matrix starts resolving after 15 seconds of wall time. Unthrottled
    # rendering would run extra rain ticks before reaching that transition.
    command = [
        "ttfx", "-i", str(branding), "--frame-rate", str(CAPTURE_FPS),
        "--canvas-width", str(COLS), "--canvas-height", str(ROWS),
        "--ignore-terminal-dimensions", "--anchor-canvas", "c", "--anchor-text", "c",
        "--reuse-canvas", "--no-eol", "--no-restore-cursor", "--seed", "90210", "matrix",
    ]
    print("Capturing the stock Matrix effect at 120 fps.", flush=True)
    with capture.open("wb") as output:
        subprocess.run(command, stdout=output, check=True, timeout=90)


def read_frames(capture):
    with capture.open("rb") as source:
        if source.read(len(HIDE_CURSOR + FRAME_START)) != HIDE_CURSOR + FRAME_START:
            raise ValueError("Expected a 160×45 ttfx Matrix ANSI capture")

        first_frame = True
        pending = b""
        while chunk := source.read(256 * 1024):
            *frames, pending = (pending + chunk).split(FRAME_START)
            for frame in frames:
                if first_frame:
                    # ttfx saves the cursor again after painting its first canvas.
                    frame = frame.removesuffix(FIRST_FRAME_SUFFIX)
                    first_frame = False
                yield frame
            if len(pending) > 1024 * 1024:
                raise ValueError("Missing frame boundary in the ttfx capture")
        if not pending or first_frame:
            raise ValueError("Incomplete ttfx Matrix capture")
        yield pending


def open_font(pattern):
    filename = subprocess.check_output(
        ["fc-match", "--format", "%{file}", pattern], text=True,
    )
    if not filename:
        raise ValueError(f"Font not found for {pattern}")
    return ImageFont.truetype(filename, size=20)


def load_glyph_masks():
    monospace = open_font("JetBrainsMono Nerd Font,monospace")
    katakana = open_font("Noto Sans CJK JP:charset=ff71")
    blocks = {
        "█": (0, CELL_HEIGHT - 1),
        "▀": (0, CELL_HEIGHT // 2 - 1),
        "▄": (CELL_HEIGHT // 2, CELL_HEIGHT - 1),
    }

    @lru_cache(maxsize=256)
    def glyph_mask(character):
        mask = Image.new("L", (CELL_WIDTH, CELL_HEIGHT))
        draw = ImageDraw.Draw(mask)
        if character in blocks:
            top, bottom = blocks[character]
            draw.rectangle((0, top, CELL_WIDTH - 1, bottom), fill=255)
        else:
            font = katakana if "\uff61" <= character <= "\uff9f" else monospace
            draw.text((0, 19), character, font=font, anchor="ls", fill=255)
        return mask

    return glyph_mask


def render_frame(frame, glyph_mask):
    rows = frame.split("\n")
    if len(rows) != ROWS:
        raise ValueError(f"Expected {ROWS} rows in a frame, found {len(rows)}")
    image = Image.new("RGB", (WIDTH, HEIGHT), BLACK)
    draw = ImageDraw.Draw(image)
    foreground, background = FOREGROUND, BLACK

    def paint(text, row, column):
        for character in text:
            if ord(character) < 32:
                raise ValueError(f"Unexpected terminal control character {character!r}")
            if background != BLACK or character != " ":
                x, y = column * CELL_WIDTH, row * CELL_HEIGHT
                cell = (x, y, x + CELL_WIDTH, y + CELL_HEIGHT)
                if background != BLACK:
                    draw.rectangle((x, y, cell[2] - 1, cell[3] - 1), fill=background)
                if character != " ":
                    image.paste(foreground, cell, glyph_mask(character))
            column += 1
        return column

    for row, line in enumerate(rows):
        column, last = 0, 0
        for style in STYLE.finditer(line):
            column = paint(line[last:style.start()], row, column)
            code = style[1]
            if code == "0":
                foreground, background = FOREGROUND, BLACK
            elif code.startswith("38;2;"):
                foreground = tuple(map(int, code.split(";")[2:]))
            elif code.startswith("48;2;"):
                background = tuple(map(int, code.split(";")[2:]))
            else:
                raise ValueError(f"Unsupported terminal styling {code!r}")
            last = style.end()
        column = paint(line[last:], row, column)
        if column != COLS:
            raise ValueError(f"Expected {COLS} columns on row {row + 1}, found {column}")
    return image


def text_lines(text):
    return [line.strip() for line in text.splitlines() if line.strip()]


def encode_video(capture, output, branding_text, glyph_mask):
    command = [
        "ffmpeg", "-hide_banner", "-loglevel", "error", "-filter_threads", "2",
        "-f", "rawvideo", "-pixel_format", "rgb24", "-video_size", f"{WIDTH}x{HEIGHT}",
        "-framerate", str(VIDEO_FPS), "-i", "-", "-an", "-c:v", "libx264",
        "-crf", "16", "-preset", "fast", "-threads", "4", "-pix_fmt", "yuv420p",
        "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
        "-movflags", "+faststart", str(output),
    ]
    encoder = subprocess.Popen(command, stdin=subprocess.PIPE)
    try:
        with encoder.stdin as sink:
            # At 30 fps, each of the 120 fps source frames has four times
            # its original duration. This also keeps the final resolved logo.
            for count, source_frame in enumerate(read_frames(capture), start=1):
                frame = source_frame.decode("utf-8")
                sink.write(render_frame(frame, glyph_mask).tobytes())
                if count % 780 == 0:
                    print(f"Rendered {count} frames.", flush=True)
            if text_lines(STYLE.sub("", frame)) != text_lines(branding_text):
                raise ValueError("The capture's final frame does not match the branding text")
        if encoder.wait():
            raise RuntimeError("ffmpeg failed to encode the Matrix video")
    except BaseException:
        encoder.kill()
        encoder.wait()
        raise
    return count


def main():
    parser = argparse.ArgumentParser(
        description=__doc__,
        epilog="Requires Pillow, fontconfig, and FFmpeg with libx264. A fresh capture also needs ttfx.",
    )
    parser.add_argument("--branding", type=Path, default=DEFAULT_BRANDING,
                        help="Omarchy branding text (default: %(default)s)")
    parser.add_argument("--capture", type=Path,
                        help="reuse a 160×45, 120 fps ttfx ANSI capture of the same branding")
    parser.add_argument("--output", type=Path, required=True,
                        help="destination MP4; replace it after the full render succeeds")
    args = parser.parse_args()
    branding = args.branding.expanduser().resolve()
    capture = args.capture.expanduser().resolve() if args.capture else None
    output = args.output.expanduser().absolute()

    if Image is None:
        raise RuntimeError("Pillow is required (python-pillow on Arch)")
    commands = ["fc-match", "ffmpeg"] + ([] if capture else ["ttfx"])
    missing = [command for command in commands if not shutil.which(command)]
    if missing:
        raise RuntimeError(f"Missing required command(s): {', '.join(missing)}")
    if not branding.is_file() or (capture and not capture.is_file()):
        raise ValueError("Branding and any existing capture must be regular files")
    if not output.parent.is_dir() or output.is_dir():
        raise ValueError(f"Expected an output file in an existing directory: {output}")
    if output.resolve() in (branding, capture):
        raise ValueError("Output must differ from the branding and capture paths")

    branding_text = branding.read_text(encoding="utf-8").replace("\t", " " * 4)
    if not branding_text.strip():
        raise ValueError(f"Branding file is empty: {branding}")
    glyph_mask = load_glyph_masks()
    with tempfile.TemporaryDirectory(prefix="omarchy-matrix-") as capture_dir:
        if capture is None:
            capture = Path(capture_dir) / "matrix.ansi"
            capture_matrix(branding, capture)
        # Stage next to the destination so replacing it is atomic.
        with tempfile.TemporaryDirectory(prefix=".matrix-render-", dir=output.parent) as output_dir:
            staged_output = Path(output_dir) / "matrix.mp4"
            frames = encode_video(capture, staged_output, branding_text, glyph_mask)
            os.replace(staged_output, output)
    print(f"Saved {frames} frames ({frames / VIDEO_FPS:.2f} seconds) to {output}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        print(f"render-matrix: {error}", file=sys.stderr)
        sys.exit(1)
    except KeyboardInterrupt:
        sys.exit(130)
