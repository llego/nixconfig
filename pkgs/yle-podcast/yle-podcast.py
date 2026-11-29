#!/usr/bin/env python3
"""Download a Yle series and publish a static, private podcast feed."""
import argparse
import calendar
import datetime as dt
import email.utils
import json
import math
import os
from pathlib import Path
import re
import subprocess
import tempfile
import xml.etree.ElementTree as ET

ITUNES = "http://www.itunes.com/dtds/podcast-1.0.dtd"
SERIES_IMAGE = "https://img.img-cdn.yle.fi/f_jpg,crop_fill,w_1400,h_1400/13-1-78568756-1789630565477"
ET.register_namespace("itunes", ITUNES)


def date_of(item):
    try:
        date = dt.datetime.fromisoformat(item["publish_timestamp"].replace("Z", "+00:00"))
        return date if date.tzinfo else None
    except (ValueError, TypeError, KeyError, AttributeError):
        return None


def cutoff(now):
    month_index = now.year * 12 + now.month - 1 - 2
    year, month = divmod(month_index, 12)
    month += 1
    return now.replace(year=year, month=month, day=min(now.day, calendar.monthrange(year, month)[1]))


def atomic(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
        temp = Path(f.name)
        try:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
            os.chmod(temp, 0o644)
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)


def feed(items, public, base, series):
    root = ET.Element("rss", {"version": "2.0"})
    channel = ET.SubElement(root, "channel")
    for tag, value in [("title", "Sällskapet"), ("link", series),
                       ("description", "Sällskapet från Yle Arenan"), ("language", "sv")]:
        ET.SubElement(channel, tag).text = value
    image = ET.SubElement(channel, "image")
    for tag, value in [("url", SERIES_IMAGE), ("title", "Sällskapet"), ("link", series)]:
        ET.SubElement(image, tag).text = value
    ET.SubElement(channel, f"{{{ITUNES}}}image", {"href": SERIES_IMAGE})
    for item in sorted(items, key=lambda x: date_of(x) or dt.datetime.min.replace(tzinfo=dt.timezone.utc), reverse=True):
        audio = public / "audio" / (item["program_id"] + ".m4a")
        if not audio.is_file():
            continue
        entry = ET.SubElement(channel, "item")
        for tag, value in [("title", item.get("episode_title") or item.get("title") or item["program_id"]),
                           ("description", item.get("description") or ""),
                           ("link", item.get("webpage") or series)]:
            ET.SubElement(entry, tag).text = str(value)
        ET.SubElement(entry, "guid", {"isPermaLink": "false"}).text = "yle:" + item["program_id"]
        date = date_of(item)
        if date:
            ET.SubElement(entry, "pubDate").text = email.utils.format_datetime(date)
        if item.get("duration_seconds"):
            ET.SubElement(entry, f"{{{ITUNES}}}duration").text = str(item["duration_seconds"])
        if item.get("thumbnail", "").startswith("https://"):
            ET.SubElement(entry, f"{{{ITUNES}}}image", {"href": item["thumbnail"]})
        ET.SubElement(entry, "enclosure", {"url": base.rstrip("/") + "/audio/" + audio.name,
                                            "length": str(audio.stat().st_size), "type": "audio/mp4"})
    return ET.tostring(root, encoding="utf-8", xml_declaration=True)


def validate_audio(path, expected_duration):
    if path.stat().st_size == 0:
        raise ValueError("empty audio file")
    probe = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                            "-of", "json", str(path)], check=True, capture_output=True, text=True, timeout=120)
    duration = float(json.loads(probe.stdout)["format"]["duration"])
    if not math.isfinite(duration) or duration <= 0:
        raise ValueError("invalid audio duration")
    if expected_duration is not None:
        expected = float(expected_duration)
        if not math.isfinite(expected) or expected <= 0:
            raise ValueError("invalid expected duration")
        if abs(duration - expected) > max(5, expected * 0.01):
            raise ValueError(f"audio duration {duration:.1f}s differs from expected {expected:.1f}s")
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-xerror", "-i", str(path),
                    "-map", "0:a:0", "-f", "null", "-"], check=True, timeout=1800)


def sync(data, series, base, now=None):
    now = now or dt.datetime.now(dt.timezone.utc)
    public = data / "public"
    audio_dir = public / "audio"
    audio_dir.mkdir(parents=True, exist_ok=True)
    state_file = data / "episodes.json"
    stored = json.loads(state_file.read_text()) if state_file.exists() else {}
    result = subprocess.run(["yle-dl", "--showmetadata", series], check=True, capture_output=True, text=True, timeout=900)
    discovered = json.loads(result.stdout)
    if not isinstance(discovered, list):
        raise ValueError("unexpected metadata response")
    def publish():
        atomic(state_file, json.dumps(stored, ensure_ascii=False, indent=2).encode())
        atomic(public / "feed.xml", feed(stored.values(), public, base, series))

    failures = []
    for item in discovered:
        episode_id = item.get("program_id", "")
        if not re.fullmatch(r"1-\d+", episode_id):
            failures.append("episode without valid program ID")
            continue
        date = date_of(item)
        if date and date < cutoff(now):
            continue
        target = audio_dir / (episode_id + ".m4a")
        if not target.exists():
            try:
                with tempfile.TemporaryDirectory(dir=data, prefix="download-") as tmp:
                    video = Path(tmp) / "episode.mp4"
                    output = Path(tmp) / "audio.m4a"
                    subprocess.run(["yle-dl", "--resolution", "288", "--preferformat", "mp4", "-o", str(video),
                                    "https://areena.yle.fi/" + episode_id], check=True, timeout=7200)
                    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", str(video), "-map", "0:a:0",
                                    "-c:a", "copy", "-movflags", "+faststart", str(output)], check=True, timeout=1800)
                    validate_audio(output, item.get("duration_seconds"))
                    os.chmod(output, 0o644)
                    os.replace(output, target)
            except (subprocess.SubprocessError, OSError, ValueError, KeyError) as exc:
                failures.append(f"{episode_id}: {exc}")
                continue
        elif episode_id not in stored:
            # A previous run may have stopped between promoting audio and saving state.
            try:
                validate_audio(target, item.get("duration_seconds"))
            except (subprocess.SubprocessError, OSError, ValueError, KeyError) as exc:
                failures.append(f"{episode_id}: existing untracked audio failed validation: {exc}")
                continue
        stored[episode_id] = {key: item[key] for key in ("program_id", "episode_title", "title", "description", "webpage", "publish_timestamp", "duration_seconds", "thumbnail") if key in item}
        publish()
    expired = [key for key, item in stored.items() if date_of(item) and date_of(item) < cutoff(now)]
    for key in expired:
        del stored[key]
    publish()
    # Also recover from interruption after publishing the new state/feed.
    for path in audio_dir.glob("*.m4a"):
        if re.fullmatch(r"1-\d+", path.stem) and path.stem not in stored:
            path.unlink(missing_ok=True)
    if failures:
        raise RuntimeError("; ".join(failures))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", type=Path, required=True)
    parser.add_argument("--series", required=True)
    parser.add_argument("--base-url", required=True)
    args = parser.parse_args()
    sync(args.data, args.series, args.base_url)
