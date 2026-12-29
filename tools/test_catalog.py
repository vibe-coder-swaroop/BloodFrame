import unittest
from catalog import collect, search

class Catalog(unittest.TestCase):
    def test_collects_nested_and_searches(self):
        found = {}
        collect([{"kind": "group", "children": [{"kind": "rect", "radius": 4}]}], found)
        self.assertEqual(found, {"group": {}, "rect": {"radius": 4}})
        self.assertEqual(search(found, "radi"), ["rect"])

if __name__ == "__main__":
    unittest.main()
