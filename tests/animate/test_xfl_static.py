import unittest
from pathlib import Path
from xfl_static_to_svg import convert, edges_to_path

ROOT=Path(__file__).parent
MAP={"BadgeBase":"badge_base","BadgeLight":"badge_light","BadgeDetail":"badge_detail"}

class BridgeTests(unittest.TestCase):
    def test_actual_fla_xfl_match(self):
        a=convert(ROOT/"neutral_fixture.fla",MAP)
        b=convert(ROOT/"actual-neutral-xfl",MAP)
        self.assertEqual(a,b)
        self.assertEqual(a,(ROOT/"neutral_xfl_mapped.svg").read_bytes())
    def test_revised(self):
        x=convert(ROOT/"actual-neutral-xfl-revised",MAP)
        self.assertEqual(x,(ROOT/"neutral_xfl_mapped_revised.svg").read_bytes())
        self.assertIn(b"#227799",x)
        self.assertIn(b"L 211 82",x)
    def test_missing_mapping(self):
        with self.assertRaisesRegex(ValueError,"explicit stable ID"):
            convert(ROOT/"neutral_fixture.fla",{"BadgeBase":"base"})
    def test_duplicate_mapping(self):
        with self.assertRaisesRegex(ValueError,"unique"):
            convert(ROOT/"neutral_fixture.fla",{k:"same" for k in MAP})
    def test_mapped_but_missing_name(self):
        with self.assertRaisesRegex(ValueError,"absent"):
            convert(ROOT/"neutral_fixture.fla",{**MAP,"NoSuchLayer":"other"})
    def test_unclosed_fill(self):
        with self.assertRaisesRegex(ValueError,"open edge boundary"):
            edges_to_path("!0 0|20 20",True)
    def test_disconnected_edges(self):
        with self.assertRaisesRegex(ValueError,"Non-contiguous"):
            edges_to_path("!0 0|20 20!40 40|50 50",False)
    def test_unknown_edge_encoding(self):
        with self.assertRaisesRegex(ValueError,"Unsupported XFL edge syntax"):
            edges_to_path("!#BE.80 0|20 20",False)
    def test_bad_tuple(self):
        with self.assertRaises(ValueError):
            edges_to_path("!0 0[20 0|20 20",False)
    def test_folder_symbol_not_guessed(self):
        with self.assertRaises(ValueError):
            convert(ROOT/"synthetic-xfl",{"Badge":"badge","Detail":"detail","Background":"background"})

if __name__=="__main__":unittest.main(verbosity=2)
