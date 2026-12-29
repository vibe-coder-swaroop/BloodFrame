import unittest
from check_video import flashes, seam

class CheckVideo(unittest.TestCase):
    def test_strobe(self):
        self.assertEqual(flashes([0, 200] * 30, 30), 1 / 30)
    def test_steady_fade(self):
        self.assertIsNone(flashes(list(range(0, 250, 5)), 30))
    def test_slow_blink(self):
        self.assertIsNone(flashes(([0] * 30 + [200] * 30) * 4, 30))
    def test_loop_jump(self):
        frames = [bytes([v] * 4) for v in range(0, 100, 2)]
        self.assertIsNotNone(seam(frames))
        self.assertIsNone(seam(frames + frames[::-1]))

if __name__ == "__main__":
    unittest.main()
