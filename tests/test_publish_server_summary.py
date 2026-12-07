#!/usr/bin/env python3

from __future__ import annotations

import pathlib
import shlex
import subprocess
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
RC = ROOT / "shell/rc-additions.sh"


class PublishServerSummaryTests(unittest.TestCase):
    def run_zsh(self, expression: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [
                "zsh",
                "-f",
                "-c",
                f"zoxide() {{ print ':'; }}; source {shlex.quote(str(RC))}; {expression}",
            ],
            text=True,
            capture_output=True,
            check=False,
        )

    def test_warning_helper_is_quiet_when_no_server_step_was_skipped(self) -> None:
        result = self.run_zsh("_publish_server_warning ''")

        self.assertEqual(0, result.returncode, result.stderr)
        self.assertEqual("", result.stdout)

    def test_warning_helper_prints_a_prominent_final_summary(self) -> None:
        result = self.run_zsh("_publish_server_warning 'edge staging copy'")

        self.assertEqual(0, result.returncode, result.stderr)
        self.assertEqual(
            "publish: WARNING — local/GitHub publish completed; "
            "server steps skipped: edge staging copy\n",
            result.stdout,
        )

    def test_nonfatal_server_steps_feed_the_final_summary(self) -> None:
        text = RC.read_text(encoding="utf-8")

        self.assertIn('server_steps_skipped="edge staging copy"', text)
        self.assertIn('server_steps_skipped="provenance tag $tag"', text)
        self.assertGreaterEqual(
            text.count('_publish_server_warning "$server_steps_skipped"'), 2
        )


if __name__ == "__main__":
    unittest.main()