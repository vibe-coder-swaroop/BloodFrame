import unittest
from verify_layout import check, check_text

def levels(*layers):
    return [level for level, _ in check({"width": 100, "height": 100, "layers": list(layers)})]

def card(**extra):
    return {"kind": "glass_card", "from": 0, "duration": 10, "x": 0, "y": 0, "w": 50, "h": 50, **extra}

class VerifyLayout(unittest.TestCase):
    def test_clean(self):
        self.assertEqual(levels(card(), card(x=50)), [])
    def test_off_screen(self):
        self.assertEqual(levels(card(x=200)), ["error"])
        self.assertEqual(levels(card(x=80)), ["warning"])
    def test_overlap_needs_shared_time(self):
        self.assertEqual(levels(card(), card(x=10)), ["warning"])
        self.assertEqual(levels(card(), card(x=10, **{"from": 10})), [])
    def test_chart_y_is_baseline(self):
        self.assertEqual(levels(card(kind="bar_chart", y=100)), [])
    def test_contained_box_is_fine(self):
        self.assertEqual(levels(card(), card(x=10, y=10, w=20, h=20)), [])
    def test_text_width(self):
        scene = {"width": 100, "layers": [card()]}
        self.assertEqual(len(list(check_text(scene, ["l0_title\t90\t20\t8"]))), 1)
        self.assertEqual(list(check_text(scene, ["l0_title\t20\t20\t8"])), [])
    def test_bad_duration(self):
        self.assertIn("error", levels(card(duration=0)))

if __name__ == "__main__":
    unittest.main()
