import unittest, subprocess, signal, os
import monitor
class Actions(unittest.TestCase):
 def test_signals(self):
  for force in (False,True):
   with subprocess.Popen(['sleep','30']) as p:
    try:
     start=monitor.snapshot()[str(p.pid)][2]
     with self.assertRaises(ValueError): monitor.stop(p.pid,start+1,force)
     self.assertIsNone(p.poll())
     monitor.stop(p.pid,start,force)
     self.assertEqual(p.wait(timeout=2),-signal.SIGKILL if force else -signal.SIGTERM)
    finally:
     if p.poll() is None: p.kill()
if __name__=='__main__': unittest.main()
