"""Check the installed distribution, CLI entry points, and bundled dashboard."""
from importlib import metadata, resources
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import streamlink_recorder


class PackagingTests(unittest.TestCase):
    def test_distribution_resources_and_commands(self):
        distribution = metadata.distribution('better-streamlink-recorder')
        self.assertTrue(distribution.version)
        dashboard = resources.files('streamlink_recorder').joinpath('dashboard.html').read_bytes()
        self.assertIn(b'Active capture', dashboard)
        commands = {entry.name: entry for entry in distribution.entry_points
                    if entry.group == 'console_scripts'}
        self.assertIn('recorder-media', commands)
        self.assertIn('recorder-healthcheck', commands)
        for entry in commands.values():
            with self.subTest(command=entry.name):
                self.assertTrue(callable(entry.load()))
        if os.environ.get('RECORDER_REQUIRE_WHEEL') == 'true':
            source = Path(__file__).resolve().parents[1] / 'src'
            self.assertFalse(Path(streamlink_recorder.__file__).resolve().is_relative_to(source))
            self.assertNotIn('"editable": true', distribution.read_text('direct_url.json') or '')

    def test_module_and_console_command_outside_checkout(self):
        with tempfile.TemporaryDirectory() as directory:
            for command in ([sys.executable, '-I', '-m', 'streamlink_recorder.media', '--help'],
                            ['recorder-media', '--help']):
                result = subprocess.run(command, cwd=directory, capture_output=True, text=True, timeout=10)
                self.assertEqual(0, result.returncode, result.stderr)
                self.assertIn('normalize', result.stdout)

    def test_validation_import_is_safe_and_cli_reports_invalid_settings(self):
        environment = {**os.environ, 'YOUTUBE_THUMBNAIL_TIMESTAMP': 'invalid'}
        result = subprocess.run([sys.executable, '-I', '-c',
                                 'import streamlink_recorder.validate_content'],
                                env=environment, capture_output=True, text=True, timeout=10)
        self.assertEqual(0, result.returncode, result.stderr)
        result = subprocess.run([sys.executable, '-I', '-m', 'streamlink_recorder.validate_content'],
                                env=environment, capture_output=True, text=True, timeout=10)
        self.assertEqual(1, result.returncode)
        self.assertTrue(result.stderr.strip())


if __name__ == '__main__':
    unittest.main()
