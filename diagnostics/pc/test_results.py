"""Tests of results.py, with a stand-in for adb. Run: python3 -m unittest discover -s diagnostics/pc"""

import contextlib
import io
import json
import os
import socket
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).parent))
import results


def run(at, *checks, app="0.0.8"):
    return json.dumps(
        {
            "at": at,
            "app": app,
            "phone": "Google Pixel 6a",
            "android": "17",
            "patch": "2026-12-05",
            "checks": [
                {"check": name, "title": name.title(), "outcome": outcome, "why": why, **more}
                for name, outcome, why, more in checks
            ],
        }
    )


FIRST = run(
    "2026-12-24T14:38:00.000Z",
    ("wifi", "passed", "", {}),
    ("battery", "failed", "Holds 79 %", {"measured": {"battery": [{"level": 63, "charge": 2190.0}]}}),
    ("vibration", "failed", "Felt nothing", {}),
)
SECOND = run("2026-12-24T15:00:00.000Z", ("vibration", "untested", "Vibration is off", {}))
FOLDER = "/sdcard/Android/data/com.kuhy.diagnostics/files/records"


class FakeAdb:
    """Answers the few adb commands that results.py uses."""

    def __init__(self):
        self.listed = "PIXEL:15555\tdevice\nemulator-5554\tdevice\nOTHER\toffline\n"
        self.serials = {"PIXEL:15555": "PIXEL", "PIXEL": "PIXEL"}
        self.files = {"2026-12-24T14-38-00.000Z.json": FIRST}
        self.calls = []
        self.hangs = None

    def __call__(self, command, **options):
        assert options["timeout"], "a phone far away may never answer"
        self.calls.append(command[1:])
        if self.hangs and self.hangs in command:
            raise subprocess.TimeoutExpired(command, options["timeout"])
        code, out = 0, ""
        match command[1:]:
            case ["devices"]:
                out = "List of devices attached\n" + self.listed + "\n"
            case ["-s", name, "shell", "getprop ro.serialno"]:
                out = self.serials[name] + "\n"
            case ["-s", _, "shell", listing] if listing.startswith("ls "):
                code, out = (0, "\n".join([*self.files, "new"])) if self.files else (1, "")
            case ["-s", _, "pull", source, target]:
                Path(target).write_text(self.files[source.removeprefix(FOLDER + "/")])
            case _:
                raise AssertionError(command)
        return subprocess.CompletedProcess(command, code, out, "ls: No such file or directory" if code else "")


class ResultsTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.state = Path(folder.name) / "diagnostics"
        self.adb = FakeAdb()
        for patch in (
            mock.patch.object(results, "STATE", self.state),
            mock.patch.object(results.subprocess, "run", self.adb),
            mock.patch.object(results, "adb_runs", lambda: True),
            mock.patch.dict(os.environ, {"TZ": "UTC"}),
        ):
            patch.start()
            self.addCleanup(patch.stop)

    def main(self, *arguments):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            code = results.main(list(arguments))
        return code, out.getvalue()

    def pulls(self):
        return [call for call in self.adb.calls if "pull" in call]

    def test_fetches_each_run_once_and_whole(self):
        self.assertEqual(self.main("pull")[0], 0)
        self.assertEqual([p.name for p in self.state.rglob("*") if p.is_file()], ["2026-12-24T14-38-00.000Z.json"])
        self.assertEqual((self.state / "PIXEL/2026-12-24T14-38-00.000Z.json").read_text(), FIRST)
        self.main("pull")
        self.assertEqual(len(self.pulls()), 1)

    def test_leaves_emulators_and_absent_phones_alone(self):
        self.main("pull")
        self.assertFalse([call for call in self.adb.calls if "emulator-5554" in call or "OTHER" in call])

    def test_a_phone_on_cable_and_network_is_one_phone(self):
        self.adb.listed = "PIXEL\tdevice\nPIXEL:15555\tdevice\n"
        self.main("pull")
        self.assertEqual(len(self.pulls()), 1)
        self.assertEqual([p.name for p in self.state.iterdir()], ["PIXEL"])

    def test_a_named_emulator_is_asked(self):
        self.adb.serials["emulator-5554"] = "EMULATOR"
        self.main("pull", "--serial", "emulator-5554")
        self.assertEqual([p.name for p in self.state.iterdir()], ["EMULATOR"])

    def test_a_phone_without_runs_is_fine(self):
        self.adb.files = {}
        self.assertEqual(self.main("pull"), (0, ""))
        self.assertIn("No runs yet", self.main("show")[1])

    def test_a_phone_that_stops_answering_is_tried_again_next_time(self):
        self.adb.hangs = "pull"
        code, out = self.main("pull")
        self.assertEqual(code, 0)
        self.assertIn("PIXEL:15555", out)
        self.assertEqual([p for p in self.state.rglob("*.json")], [])
        self.adb.hangs = None
        self.main("pull")
        self.assertEqual(len([p for p in self.state.rglob("*.json")]), 1)

    def test_does_not_start_an_adb_server(self):
        with mock.patch.object(results, "adb_runs", lambda: False):
            self.assertEqual(self.main("pull")[0], 0)
        self.assertEqual(self.adb.calls, [])

    def test_tells_the_newest_outcome_of_each_check_and_why(self):
        self.adb.files["2026-12-24T15-00-00.000Z.json"] = SECOND
        code, out = self.main()
        self.assertEqual(code, 0)
        self.assertIn("Google Pixel 6a", out)
        self.assertIn("1 failed, 1 untested, 1 passed", out)
        self.assertRegex(out, r"FAILED +Battery .*2026-12-24.*0\.0\.8")
        self.assertIn("Holds 79 %", out)
        self.assertIn('"level": 63', out)
        self.assertRegex(out, r"untested +Vibration")
        self.assertIn("Vibration is off", out)
        self.assertNotIn("Felt nothing", out)
        self.assertNotIn("Wifi", out)

    def test_a_skipped_check_keeps_its_last_real_outcome(self):
        self.adb.files["2026-12-24T15-00-00.000Z.json"] = run(
            "2026-12-24T15:00:00.000Z", ("battery", "untested", "Skipped", {}), ("light", "untested", "Skipped", {})
        )
        out = self.main()[1]
        self.assertIn("Holds 79 %", out)
        self.assertRegex(out, r"untested +Light")

    def test_a_part_that_android_does_not_find_is_told(self):
        self.adb.files = {
            "2026-12-24T14-38-00.000Z.json": run(
                "2026-12-24T14:38:00.000Z", ("nfc", "absent", "This phone has none", {})
            )
        }
        out = self.main()[1]
        self.assertIn("1 absent", out)
        self.assertRegex(out, r"absent +Nfc")

    def test_show_leaves_the_phone_alone(self):
        self.main("show")
        self.assertEqual(self.adb.calls, [])

    def test_history_lists_every_run(self):
        self.adb.files["2026-12-24T15-00-00.000Z.json"] = SECOND
        out = self.main("history")[1]
        self.assertIn("Felt nothing", out)
        self.assertIn("Vibration is off", out)

    def test_long_measurements_are_cut_and_say_where_the_rest_is(self):
        samples = [[9.81, 0.02, 0.1]] * 200
        self.adb.files = {
            "2026-12-24T14-38-00.000Z.json": run(
                "2026-12-24T14:38:00.000Z",
                ("vibration", "failed", "Felt nothing", {"measured": {"accelerometer": [samples]}}),
            )
        }
        out = self.main()[1]
        self.assertLess(max(map(len, out.splitlines())), 250)
        self.assertIn(str(self.state / "PIXEL"), out)

    def test_a_broken_file_does_not_hide_the_others(self):
        self.adb.files["2026-12-24T15-00-00.000Z.json"] = "{"
        out = self.main()[1]
        self.assertIn("Holds 79 %", out)
        self.assertIn("2026-12-24T15-00-00.000Z.json", out)


class AdbRunsTest(unittest.TestCase):
    def test_tells_whether_a_server_listens(self):
        with socket.create_server(("127.0.0.1", 0)) as server:
            port = server.getsockname()[1]
            with mock.patch.dict(os.environ, {"ANDROID_ADB_SERVER_PORT": str(port)}):
                self.assertTrue(results.adb_runs())
        with mock.patch.dict(os.environ, {"ANDROID_ADB_SERVER_PORT": str(port)}):
            self.assertFalse(results.adb_runs())


if __name__ == "__main__":
    unittest.main()
