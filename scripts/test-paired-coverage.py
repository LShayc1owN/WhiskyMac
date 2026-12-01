"""Exercise acceptance validation without running Swift or forging coverage counters."""

import argparse
import contextlib
import io
import json
from pathlib import Path
import runpy
import tempfile
import unittest
from unittest.mock import Mock, patch
import zipfile


SCRIPT = runpy.run_path(str(Path(__file__).with_name("paired-coverage.py")))


class CollectionTests(unittest.TestCase):
    def mode(self, system, compatibility=False, peer=None):
        return SCRIPT["collection_mode"](
            argparse.ArgumentParser(), system, argparse.Namespace(compatibility=compatibility, peer=peer))

    def test_acceptance_requires_macos_15_or_27(self):
        self.assertEqual(self.mode("15"), "acceptance")
        self.assertEqual(self.mode("27"), "acceptance")
        for system in ("14", "25", "26", "28"):
            with self.subTest(system=system), contextlib.redirect_stderr(io.StringIO()) as error:
                with self.assertRaises(SystemExit) as result:
                    self.mode(system)
                self.assertEqual(result.exception.code, 2)
                self.assertIn("macOS 15 or 27", error.getvalue())

    def test_macos_26_compatibility_is_standalone(self):
        self.assertEqual(self.mode("26", compatibility=True), "compatibility")
        for system, peer in (("27", None), ("26", Path("coverage-macos-15.zip"))):
            with self.subTest(system=system, peer=peer), contextlib.redirect_stderr(io.StringIO()) as error:
                with self.assertRaises(SystemExit):
                    self.mode(system, compatibility=True, peer=peer)
                self.assertIn("standalone macOS 26 run", error.getvalue())


class PairTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.work = Path(directory.name)
        self.local = dict(os="27.2.1", tests_passed=True, inputs="inputs", xcode="Xcode build", swift="Swift version",
                          root="/WhiskyMac", revision="revision", lines={"File.swift": [90, 100]})

    def check(self, with_profile=True, **changes):
        peer = dict(self.local, os="15.8.3") | changes
        path = self.work / "peer.zip"
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("manifest.json", json.dumps(peer))
            if with_profile:
                archive.writestr("default.profdata", b"fixture")
        return SCRIPT["check_pair"](path, self.local, self.work / "local.profdata", "binary", "", self.work)

    def test_rejects_incompatible_packages_before_using_llvm(self):
        for changes, message in [
            ({"os": "27.0"}, "one run on macOS 15 and one on macOS 27"),
            ({"os": "26.3"}, "one run on macOS 15 and one on macOS 27"),
            ({"tests_passed": False}, "peer test run failed"),
            ({"with_profile": False}, "no per-file counts or execution profile"),
            ({"inputs": "different"}, "package and test inputs differ"),
            ({"xcode": "different"}, "Xcode build differ"),
            ({"swift": "different"}, "Swift version differ"),
        ]:
            with self.subTest(changes=changes), self.assertRaisesRegex(ValueError, message):
                self.check(**changes)

    def test_per_file_counts_and_exact_threshold(self):
        for covered, expected in ((94, False), (95, True)):
            with self.subTest(covered=covered), patch.dict(SCRIPT["check_pair"].__globals__, {
                "line_counts": Mock(side_effect=[self.local["lines"], {"File.swift": [covered, 100]}])
            }), patch.object(SCRIPT["subprocess"], "run"), contextlib.redirect_stdout(io.StringIO()):
                result = self.check()
                self.assertEqual(result["passed"], expected)
                self.assertEqual(result["minimum"], 95)

        with patch.dict(SCRIPT["check_pair"].__globals__, {
            "line_counts": Mock(return_value={"File.swift": [89, 100]})
        }), self.assertRaisesRegex(ValueError, "does not reproduce"):
            self.check()


if __name__ == "__main__":
    unittest.main()
