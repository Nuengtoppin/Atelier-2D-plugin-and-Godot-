"""Exercise the actual PowerShell manifest without starting or modifying Godot."""
import unittest

from tools import run_checks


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
