import datetime as dt
import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as ET

spec = importlib.util.spec_from_file_location("podcast", Path(__file__).with_name("yle-podcast.py"))
podcast = importlib.util.module_from_spec(spec)
spec.loader.exec_module(podcast)


class PodcastTests(unittest.TestCase):
    def test_calendar_cutoff(self):
        self.assertEqual(podcast.cutoff(dt.datetime(2026, 5, 31, tzinfo=dt.timezone.utc)).date(), dt.date(2026, 3, 31))
        self.assertEqual(podcast.cutoff(dt.datetime(2026, 5, 30, tzinfo=dt.timezone.utc)).date(), dt.date(2026, 3, 30))
        self.assertEqual(podcast.cutoff(dt.datetime(2026, 4, 30, tzinfo=dt.timezone.utc)).date(), dt.date(2026, 2, 28))

    def test_feed_and_retention(self):
        with tempfile.TemporaryDirectory() as directory:
            data = Path(directory)
            audio = data / "public/audio"
            audio.mkdir(parents=True)
            items = {"1-1": {"program_id": "1-1", "publish_timestamp": "2026-01-01T00:00:00+00:00"},
                     "1-2": {"program_id": "1-2", "episode_title": "A & B", "publish_timestamp": "2026-05-01T00:00:00+00:00"},
                     "1-3": {"program_id": "1-3"}}
            (data / "episodes.json").write_text(json.dumps(items))
            for key in items:
                (audio / f"{key}.m4a").write_bytes(b"audio")
            with patch.object(podcast.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, stdout="[]")):
                podcast.sync(data, "https://yle.fi/series", "https://private.example", dt.datetime(2026, 6, 1, tzinfo=dt.timezone.utc))
            self.assertFalse((audio / "1-1.m4a").exists())
            self.assertTrue((audio / "1-3.m4a").exists())
            root = ET.parse(data / "public/feed.xml")
            entries = root.findall("./channel/item")
            self.assertEqual(len(entries), 2)
            self.assertEqual(entries[0].findtext("title"), "A & B")
            self.assertEqual(entries[0].find("enclosure").attrib["length"], "5")

    def test_discovery_failure_preserves_feed(self):
        with tempfile.TemporaryDirectory() as directory:
            data = Path(directory)
            (data / "public/audio").mkdir(parents=True)
            (data / "public/feed.xml").write_text("old feed")
            with patch.object(podcast.subprocess, "run", side_effect=subprocess.CalledProcessError(1, "yle-dl")):
                with self.assertRaises(subprocess.CalledProcessError):
                    podcast.sync(data, "series", "base")
            self.assertEqual((data / "public/feed.xml").read_text(), "old feed")

    def test_failed_download_does_not_publish_incomplete_episode(self):
        item = {"program_id": "1-10", "publish_timestamp": "2026-05-01T00:00:00+00:00"}
        with tempfile.TemporaryDirectory() as directory:
            data = Path(directory)
            responses = [subprocess.CompletedProcess([], 0, stdout=json.dumps([item])),
                         subprocess.CalledProcessError(1, "yle-dl")]
            with patch.object(podcast.subprocess, "run", side_effect=responses):
                with self.assertRaises(RuntimeError):
                    podcast.sync(data, "series", "base", dt.datetime(2026, 6, 1, tzinfo=dt.timezone.utc))
            self.assertEqual(ET.parse(data / "public/feed.xml").findall("./channel/item"), [])
            self.assertFalse((data / "public/audio/1-10.m4a").exists())

    def test_artwork_in_feed_and_metadata_refresh(self):
        item = {"program_id": "1-10", "episode_title": "Episode",
                "publish_timestamp": "2026-05-01T00:00:00+00:00",
                "thumbnail": "https://images.cdn.yle.fi/example"}
        with tempfile.TemporaryDirectory() as directory:
            data = Path(directory)
            audio = data / "public/audio"
            audio.mkdir(parents=True)
            (audio / "1-10.m4a").write_bytes(b"audio")
            (data / "episodes.json").write_text(json.dumps({"1-10": item}))
            with patch.object(podcast.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, stdout=json.dumps([item]))) as run:
                podcast.sync(data, "series", "base", dt.datetime(2026, 6, 1, tzinfo=dt.timezone.utc))
            self.assertEqual(run.call_count, 1)  # Existing audio is not downloaded again.
            root = ET.parse(data / "public/feed.xml")
            channel = root.find("channel")
            self.assertEqual(channel.findtext("image/url"), podcast.SERIES_IMAGE)
            self.assertEqual(channel.find(f"{{{podcast.ITUNES}}}image").get("href"), podcast.SERIES_IMAGE)
            self.assertEqual(channel.find(f"item/{{{podcast.ITUNES}}}image").get("href"), item["thumbnail"])
            self.assertEqual(json.loads((data / "episodes.json").read_text())["1-10"]["thumbnail"], item["thumbnail"])

    def test_incremental_publish_survives_interruption(self):
        items = [{"program_id": "1-10"}, {"program_id": "1-11"}]
        with tempfile.TemporaryDirectory() as directory:
            data = Path(directory)
            def run(command, **kwargs):
                if "--showmetadata" in command:
                    return subprocess.CompletedProcess(command, 0, stdout=json.dumps(items))
                if command[0] == "yle-dl":
                    if command[-1].endswith("1-11"):
                        raise KeyboardInterrupt()
                    Path(command[command.index("-o") + 1]).write_bytes(b"video")
                else:
                    Path(command[-1]).write_bytes(b"audio")
                return subprocess.CompletedProcess(command, 0)
            with patch.object(podcast.subprocess, "run", side_effect=run), patch.object(podcast, "validate_audio"):
                with self.assertRaises(KeyboardInterrupt):
                    podcast.sync(data, "series", "base")
            self.assertIn("1-10", json.loads((data / "episodes.json").read_text()))
            self.assertEqual(len(ET.parse(data / "public/feed.xml").findall("./channel/item")), 1)

    def test_duration_validation(self):
        with tempfile.TemporaryDirectory() as directory:
            audio = Path(directory) / "audio.m4a"
            audio.write_bytes(b"audio")
            result = subprocess.CompletedProcess([], 0, stdout='{"format":{"duration":"80"}}')
            with patch.object(podcast.subprocess, "run", return_value=result) as run:
                with self.assertRaisesRegex(ValueError, "differs"):
                    podcast.validate_audio(audio, 100)
                self.assertEqual(run.call_count, 1)
            result.stdout = '{"format":{"duration":"100"}}'
            with patch.object(podcast.subprocess, "run", return_value=result) as run:
                podcast.validate_audio(audio, 100)
                self.assertEqual(run.call_count, 2)

    def test_invalid_audio_is_not_published(self):
        item = {"program_id": "1-10", "duration_seconds": 100}
        with tempfile.TemporaryDirectory() as directory:
            data = Path(directory)
            def run(command, **kwargs):
                if "--showmetadata" in command:
                    return subprocess.CompletedProcess(command, 0, stdout=json.dumps([item]))
                if command[0] == "yle-dl":
                    Path(command[command.index("-o") + 1]).write_bytes(b"video")
                else:
                    Path(command[-1]).write_bytes(b"audio")
                return subprocess.CompletedProcess(command, 0)
            with patch.object(podcast.subprocess, "run", side_effect=run), patch.object(podcast, "validate_audio", side_effect=ValueError("bad audio")):
                with self.assertRaisesRegex(RuntimeError, "bad audio"):
                    podcast.sync(data, "series", "base")
            self.assertFalse((data / "public/audio/1-10.m4a").exists())
            self.assertEqual(ET.parse(data / "public/feed.xml").findall("./channel/item"), [])


if __name__ == "__main__":
    unittest.main()
