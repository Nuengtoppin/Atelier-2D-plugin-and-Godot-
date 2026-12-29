"""Exercise the actual PowerShell manifest without starting or modifying Godot."""
import argparse
import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

from tools import measure_ink, profile_matrix, run_checks


class RunnerTest(unittest.TestCase):
    def setUp(self):
        self.jobs = list(run_checks.jobs(run_checks.base))
        self.names = [name for name, *_ in self.jobs]

    def test_all_jobs_and_groups(self):
        self.assertEqual(self.names[0], "WarmImport")
        self.assertEqual(len(self.names), len(set(self.names)))
        self.assertEqual(run_checks.select_suites(self.jobs, "."), set(self.names))
        seen = set()
        for shard in range(1, 5):
            suites = run_checks.select_suites(self.jobs, ".", shard) - {"WarmImport"}
            self.assertTrue(suites)
            self.assertFalse(seen.intersection(suites))
            seen.update(suites)
        self.assertEqual(seen, set(self.names) - {"WarmImport"})

    def test_reopen_and_multiple_producers(self):
        self.assertEqual(run_checks.select_suites(self.jobs, "^WindowArtistRuntime$"),
                         {"WarmImport", "WindowArtist", "WindowArtistReopen", "WindowArtistRuntime"})
        self.assertEqual(run_checks.select_suites(self.jobs, "^Edit23Runtime$"),
                         {"WarmImport", "Edit23Linked", "Edit23Reopen", "Edit23Runtime"})
        self.assertEqual(run_checks.select_suites(self.jobs, "^SeamSurfaceRuntime$"),
                         {"WarmImport", "Edit13Links", "Edit14Surface", "SeamSurfaceRuntime"})
        self.assertEqual(run_checks.select_suites(self.jobs, "^Q09Actors$"),
                         {"WarmImport", "Q09Wave", "Q09Reopen", "Q09Actors"})

    def test_reopened_preferences_include_the_writer(self):
        for name, args, *_ in self.jobs:
            if "--reopen" in args:
                with self.subTest(suite=name):
                    self.assertIn(name, run_checks.PREREQUISITES)
        self.assertEqual(run_checks.select_suites(self.jobs, "^DrawingPrefs$"),
                         {"WarmImport", "DrawingHierarchy", "DrawingPrefs"})
        self.assertEqual(run_checks.select_suites(self.jobs, "^CanvasDockMixedReopen$"),
                         {"WarmImport", "CanvasDockMixed", "CanvasDockMixedReopen"})

    def test_incomplete_or_wrong_invocation(self):
        with self.assertRaises(ValueError):
            run_checks.select_suites(self.jobs, "^NotARealSuite$")
        with self.assertRaises(ValueError):
            run_checks.select_suites(self.jobs, "^LiveReopen$", 1)
        with self.assertRaises(ValueError):
            run_checks.select_suites([("Edit23Runtime",), ("Edit23Reopen",)], "^Edit23Runtime$")

    def test_graphical_suites_and_prerequisites(self):
        combined = self.jobs + list(run_checks.graphical_jobs())
        names = {name for name, *_ in combined}
        self.assertFalse(set(run_checks.PREREQUISITES) - names)
        self.assertEqual(run_checks.select_suites(combined, "^LayerOrderGPU$"),
                         {"LayerOrderGPU", "DrawOrderGroup", "WarmImport"})
        self.assertEqual(run_checks.select_suites(combined, "^PlayWave$"), {"PlayWave", "WarmImport"})
        self.assertEqual(run_checks.select_suites(combined, "^PlayWorkspace$"),
                         {"PlayWorkspace", "WorkspaceActions", "WarmImport"})
        self.assertEqual(run_checks.select_suites(combined, "^PlayArtist$"),
                         {"PlayArtist", "WindowArtistReopen", "WindowArtist", "WarmImport"})
        for name, args, *_ in combined:
            if name in run_checks.PLAY_SCENES:
                self.assertEqual(args[:2], ["--editor", run_checks.PLAY_SCENES[name]])

    def test_failed_producer_blocks_stale_consumers(self):
        # No editor or scene copy. Only isolated log files are created.
        opt = argparse.Namespace(filter="^WindowArtistRuntime$", gpu=False, play_willow=False,
                                 shard=None, godot="godot", language="en")
        called = []

        def simulate(cmd, **kwargs):
            name = Path(kwargs["stdout"].name).stem
            called.append(name)
            if name == "Python":
                kwargs["stdout"].write(b"Ran 10 tests in 0.1s\nOK")
            return argparse.Namespace(returncode=int(name == "WindowArtist"))

        with tempfile.TemporaryDirectory() as output, mock.patch.object(run_checks.subprocess, "run", simulate):
            out = Path(output)
            with contextlib.redirect_stdout(io.StringIO()), mock.patch.object(run_checks, "jobs", return_value=self.jobs):
                result = run_checks.run_suites(opt, out, out, {})
            self.assertEqual(result, 1)
            self.assertEqual(called, ["WarmImport", "WindowArtist", "Python"])
            report = json.loads((out / "results.json").read_text(encoding="utf-8"))
            for entry in report[2:4]:
                self.assertFalse(entry["ok"])
                self.assertEqual(entry["skipped"], 1)
                self.assertIn("Blocked", entry["warnings"][0])

    def test_log_cannot_hide_missing_suites_or_failures(self):
        check = run_checks.check_log
        self.assertTrue(check("PASS A\nPASS B", "Test", 0, 2, 0)["ok"])
        self.assertFalse(check("PASS A", "Test", 0, 2, 0)["ok"])
        self.assertFalse(check("PASS A", "Test", 1, 1, 0)["ok"])
        self.assertFalse(check("Ran 0 tests in 0s\nOK", "Python", 0, 0, 0)["ok"])
        self.assertTrue(check("Ran 10 tests in 1.0s\nOK", "Python", 0, 0, 0)["ok"])
        for error in ("FAIL", "SKIP", "WARNING:", "SCRIPT ERROR:", "Assertion failed", "ERROR:"):
            self.assertFalse(check("PASS A\n  " + error, "Test", 0, 1, 0)["ok"])

    def test_copy_scope(self):
        names = {"project.godot", "addons", "examples", "samples", "tests", "tools", "Workshop.tscn"}
        local = {".git", ".godot", ".github", ".env", "personal.fla", "old-project"}
        self.assertEqual(run_checks.ignore_local_files(run_checks.base, names | local), local)
        self.assertEqual(run_checks.ignore_local_files(run_checks.base / "tests", ["keep.tscn", "old.log"]),
                         {"old.log"})

    def test_profile_points_match_the_current_scripts(self):
        plugin = run_checks.base / "addons/atelier"
        for name, probes in profile_matrix.PROBES.items():
            with self.subTest(script=name):
                original = (plugin / name).read_text(encoding="utf-8")
                code = profile_matrix.instrument_code(name, original)
                for method, *_ in probes:
                    self.assertEqual(code.count(f"func _timed_{method}("), 1)
                if name.endswith("/screen_renderer.gd"):
                    self.assertIn("_Meter.triangles +=", code)
                if name.endswith("/edit_canvas.gd"):
                    self.assertIn("ink_geometry_us=ink_mid-ink_start", measure_ink.instrument_canvas(original))

    def test_comparison_scan_restores_temporary_ignore_on_error_and_preserves_existing_marker(self):
        with tempfile.TemporaryDirectory() as tmp:
            work = Path(tmp).resolve()
            (work / "tests").mkdir()
            marker = work / "tests/.gdignore"
            with self.assertRaisesRegex(RuntimeError, "profile failed"):
                with profile_matrix.profile_scan(work):
                    self.assertTrue(marker.exists())
                    raise RuntimeError("profile failed")
            self.assertFalse(marker.exists())
            marker.write_bytes(b"existing")
            with profile_matrix.profile_scan(work):
                self.assertEqual(marker.read_bytes(), b"existing")
            self.assertEqual(marker.read_bytes(), b"existing")
        with self.assertRaises(ValueError):
            with profile_matrix.profile_scan(profile_matrix.base):
                self.fail("Never run a comparison in the working tree")

    def test_reference_allows_only_the_non_executable_icon_notice_besides_scripts(self):
        script = b"addons/atelier/editor/keys.gd"
        notice = b"addons/atelier/editor/TABLER-LICENSE.txt"
        self.assertEqual(profile_matrix.comparison_paths(script + b"\0" + notice + b"\0"),
                         {Path(script.decode())})
        for path in (b"project.godot", b"samples/input.svg", b"examples/Look/Studio.tscn",
                     b"addons/atelier/runtime/TABLER-LICENSE.txt", b"addons/atelier/editor/settings.txt"):
            with self.subTest(path=path), self.assertRaises(ValueError):
                profile_matrix.comparison_paths(notice + b"\0" + path)

    def test_compare_frames_detects_dropped_duplicate_and_changed_samples(self):
        with tempfile.TemporaryDirectory() as output:
            before, after = Path(output) / "before", Path(output) / "after"
            row = "FRAME Willow/1 " + "a" * 64 + " " + "b" * 64 + "\n"
            before.write_text(row, encoding="utf-8")
            after.write_text(row, encoding="utf-8")
            with contextlib.redirect_stdout(io.StringIO()):
                profile_matrix.compare_frames(before, after, 1)
            for data in ("", row.replace("b", "c"), row.replace("/1", "/2"), row + row):
                after.write_text(data, encoding="utf-8")
                with self.assertRaises((ValueError, RuntimeError)):
                    profile_matrix.compare_frames(before, after, 1)

    def test_manifest_paths(self):
        for name, args, _, _, _ in self.jobs:
            if "--script" in args:
                path = args[args.index("--script") + 1]
                self.assertTrue(path.startswith("res://tests/godot/"), name)
                self.assertTrue((run_checks.base / path.removeprefix("res://")).is_file(), name)
            if "--editor" in args:
                self.assertIn("--", args, name)


if __name__ == "__main__":
    unittest.main()
