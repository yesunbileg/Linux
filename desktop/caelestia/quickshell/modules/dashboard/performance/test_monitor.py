import unittest, subprocess, json, pathlib
class Monitor(unittest.TestCase):
    def test_modes(self):
        for mode in ('cpu','memory','gpu','storage'):
            with self.subTest(mode=mode):
                p=pathlib.Path(__file__).with_name('monitor.py')
                self.assertTrue(p.exists(), 'collector missing')
                rows=json.loads(subprocess.check_output(['python',str(p),mode],timeout=8))
                self.assertIsInstance(rows,list)
                self.assertTrue(all(set(('name','detail','value')) <= r.keys() for r in rows))
if __name__=='__main__': unittest.main()
