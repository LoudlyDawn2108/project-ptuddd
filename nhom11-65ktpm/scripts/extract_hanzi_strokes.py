#!/usr/bin/env python3
"""Extract Make Me a Hanzi stroke data for CJK characters used in ChaiLish lessons."""

from __future__ import annotations

import argparse
import json
import re
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LESSONS_DIR = ROOT / "data" / "lessons"
DEFAULT_OUTPUT = ROOT / "src" / "app" / "assets" / "data" / "hanzi_strokes.json"
GRAPHICS_URL = (
    "https://raw.githubusercontent.com/skishore/makemeahanzi/master/graphics.txt"
)
CJK_RE = re.compile(r"[\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff]")


def collect_lesson_characters(lessons_dir: Path) -> list[str]:
    """Collect unique CJK characters from all lesson JSON files in study order."""
    ordered: list[str] = []
    seen: set[str] = set()

    def add_text(text: str) -> None:
        for ch in CJK_RE.findall(text):
            if ch not in seen:
                seen.add(ch)
                ordered.append(ch)

    def walk(value: object) -> None:
        if isinstance(value, str):
            add_text(value)
        elif isinstance(value, list):
            for item in value:
                walk(item)
        elif isinstance(value, dict):
            for item in value.values():
                walk(item)

    lesson_paths = sorted(lessons_dir.rglob("*.json"))
    if not lesson_paths:
        raise FileNotFoundError(f"No lesson JSON files found under {lessons_dir}")

    for path in lesson_paths:
        lesson = json.loads(path.read_text(encoding="utf-8"))
        # Add vocabulary headwords first so early lessons lead the selector list.
        for word in lesson.get("vocabulary", []):
            if isinstance(word, dict) and isinstance(word.get("hanzi"), str):
                add_text(word["hanzi"])
        walk(lesson)

    return ordered


def load_graphics_lines(graphics_path: Path | None, url: str) -> list[str]:
    """Read graphics.txt lines from a local file or download from GitHub."""
    if graphics_path is not None:
        return graphics_path.read_text(encoding="utf-8").splitlines()
    with urllib.request.urlopen(url, timeout=60) as resp:
        return resp.read().decode("utf-8").splitlines()


def extract_strokes(
    target_chars: list[str],
    lines: list[str],
) -> tuple[dict[str, dict[str, object]], list[str]]:
    """Filter graphics.txt entries to only target_chars while preserving order."""
    target_set = set(target_chars)
    by_char: dict[str, dict[str, object]] = {}

    for line in lines:
        stripped = line.strip()
        if not stripped:
            continue
        entry = json.loads(stripped)
        ch = entry.get("character")
        if ch in target_set and ch not in by_char:
            by_char[ch] = {
                "character": ch,
                "strokes": entry["strokes"],
                "medians": entry["medians"],
            }

    ordered = {ch: by_char[ch] for ch in target_chars if ch in by_char}
    missing = [ch for ch in target_chars if ch not in by_char]
    return ordered, missing


def format_output(characters: dict[str, dict[str, object]]) -> str:
    """Format JSON with readable metadata and one compact line per character."""
    metadata = {
        "schemaVersion": 1,
        "description": "Make Me a Hanzi stroke outlines and medians for ChaiLish lesson characters",
        "license": "Arphic Public License",
        "licenseUrl": "https://www.gnu.org/licenses/arphic-public-license.html",
        "attribution": "Derived from Make Me a Hanzi (https://github.com/skishore/makemeahanzi), based on Arphic PL KaitiM GB / BSmi00LP fonts.",
        "source": GRAPHICS_URL,
        "coordinateSystem": "1024x1024 Y-up (screen transform: Offset(x, 900 - y))",
        "characterCount": len(characters),
    }
    lines = ["{"]
    for key, value in metadata.items():
        lines.append(f"  {json.dumps(key)}: {json.dumps(value, ensure_ascii=False)},")
    lines.append('  "characters": {')
    items = list(characters.items())
    for idx, (ch, payload) in enumerate(items):
        comma = "," if idx < len(items) - 1 else ""
        encoded_key = json.dumps(ch, ensure_ascii=False)
        encoded_val = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
        lines.append(f"    {encoded_key}: {encoded_val}{comma}")
    lines.append("  }")
    lines.append("}")
    return "\n".join(lines) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--lessons-dir",
        type=Path,
        default=LESSONS_DIR,
        help="Directory containing lesson JSON files",
    )
    parser.add_argument(
        "--graphics",
        type=Path,
        default=None,
        help="Optional local graphics.txt file (downloads from GitHub if omitted)",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=DEFAULT_OUTPUT,
        help="Output path for hanzi_strokes.json",
    )
    args = parser.parse_args()

    target_chars = collect_lesson_characters(args.lessons_dir)
    lines = load_graphics_lines(args.graphics, GRAPHICS_URL)
    characters, missing = extract_strokes(target_chars, lines)

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(format_output(characters), encoding="utf-8")

    print(
        f"Extracted {len(characters)}/{len(target_chars)} characters to {args.output}"
    )
    if missing:
        print(f"Missing from graphics.txt ({len(missing)}): {''.join(missing)}")


if __name__ == "__main__":
    main()
