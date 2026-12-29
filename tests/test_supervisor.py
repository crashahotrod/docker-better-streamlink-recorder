"""Validate the actual system Supervisor configuration from application tests."""
import json
import os
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
SUPERVISOR_PYTHON = os.environ.get('SUPERVISOR_PYTHON', '/usr/bin/python3')
try:
    available = subprocess.run([SUPERVISOR_PYTHON, '-c',
        'import pwd; from supervisor.options import ServerOptions'],
        capture_output=True, timeout=10).returncode == 0
except OSError:
    available = False


@unittest.skipUnless(available, 'Supervisor configuration tests require system Python with supervisor and pwd')
class SupervisorTests(unittest.TestCase):
    def programs(self, **environment):
        # Application tests use the installed wheel's interpreter. Supervisor is
        # provided by Debian and deliberately parsed with Debian's interpreter.
        result = subprocess.run([SUPERVISOR_PYTHON, '-c', """
import json, os, pwd, sys
from supervisor.options import ServerOptions
os.environ['USER_NAME'] = pwd.getpwuid(os.getuid()).pw_name
options = ServerOptions()
options.realize(args=['-c', sys.argv[1]])
print(json.dumps({p.name: {
    'autostart': p.autostart, 'stopasgroup': p.stopasgroup,
    'killasgroup': p.killasgroup, 'stopwaitsecs': p.stopwaitsecs}
    for g in options.process_group_configs for p in g.process_configs}))
""", str(ROOT / 'docker/supervisord.conf')],
            env={**os.environ, **environment}, capture_output=True, text=True, timeout=10)
        self.assertEqual(0, result.returncode, result.stderr)
        return json.loads(result.stdout)

    def test_http_worker_can_be_enabled(self):
        programs = self.programs(UPLOAD='false', ENCODE='false', HTTP_STATUS_ENABLED='true')
        self.assertTrue(programs['streamlink_http']['autostart'])

    def test_worker_flags_and_process_group_shutdown(self):
        # Repeated enabled-to-disabled transitions catch stale defaults.
        for upload in ('true', 'false', 'true', 'false'):
            for encode in ('true', 'false'):
                with self.subTest(upload=upload, encode=encode):
                    programs = self.programs(UPLOAD=upload, ENCODE=encode, HTTP_STATUS_ENABLED='false')
                    expected = {'download': True, 'normalize': True, 'publish': True,
                                'upload': upload == 'true', 'encode': encode == 'true',
                                'status': True, 'notify': True, 'audit': True, 'http': False}
                    self.assertEqual({f'streamlink_{name}' for name in expected}, set(programs))
                    for name, enabled in expected.items():
                        process = programs[f'streamlink_{name}']
                        self.assertEqual(enabled, process['autostart'])
                        self.assertTrue(process['stopasgroup'])
                        self.assertTrue(process['killasgroup'])
                        self.assertGreaterEqual(process['stopwaitsecs'], 30)


if __name__ == '__main__':
    unittest.main(verbosity=2)
