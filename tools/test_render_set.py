import unittest
from render_set import apply

class Apply(unittest.TestCase):
    def setUp(self):
        self.scene = {"style": "glass", "layers": [{"title": "A", "x": 1}]}
    def test_changes(self):
        apply(self.scene, "layers.0.title=2027")
        apply(self.scene, "layers.0.x=40")
        self.assertEqual(self.scene["layers"][0], {"title": "2027", "x": 40})
    def test_rejects(self):
        for bad in ("styel=neon", "layers.9.x=1", "layers.0.x=big", "style"):
            with self.assertRaises(ValueError, msg=bad):
                apply(self.scene, bad)

if __name__ == "__main__":
    unittest.main()
