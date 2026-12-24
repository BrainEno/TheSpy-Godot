import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = json.loads((ROOT / "data" / "content.json").read_text(encoding="utf-8"))


class ContentIntegrityTests(unittest.TestCase):
    def test_complete_content_snapshot(self):
        self.assertEqual(len(DATA["dialogue_nodes"]), 70)
        self.assertEqual(len(DATA["interactables"]), 27)
        self.assertEqual(len(DATA["clues"]), 16)
        self.assertEqual(len(DATA["thoughts"]), 6)
        self.assertEqual(len(DATA["items"]), 8)
        self.assertEqual(len(DATA["tasks"]), 6)
        self.assertEqual(len(DATA["passive_barks"]), 12)
        self.assertEqual(set(DATA["endings"]), {
            "waterlogged_retirement", "recursive_gatekeeper", "s_perspective_departure"
        })

    def test_every_route_resolves(self):
        nodes = DATA["dialogue_nodes"]
        for item in DATA["interactables"]:
            self.assertIn(item["dialogueNodeId"], nodes, item["id"])
            for condition in item.get("conditionalDialogue", []):
                self.assertIn(condition["nodeId"], nodes, item["id"])
        for node_id, node in nodes.items():
            for field, section in (("onEnterClue", "clues"), ("onEnterItem", "items"), ("onEnterThought", "thoughts")):
                if field in node:
                    self.assertIn(node[field], DATA[section], f"{node_id}.{field}")
            for choice in node["choices"]:
                if "nextNodeId" in choice:
                    self.assertIn(choice["nextNodeId"], nodes, choice["id"])
                if "check" in choice:
                    self.assertIn(choice["check"]["successNodeId"], nodes)
                    self.assertIn(choice["check"]["failNodeId"], nodes)
                for field, section in (("addClue", "clues"), ("addItem", "items"), ("unlockThought", "thoughts"), ("triggerEnding", "endings")):
                    if field in choice:
                        self.assertIn(choice[field], DATA[section], choice["id"])

    def test_all_zones_have_meta_and_teleport(self):
        self.assertEqual(set(DATA["zones"]), {"rental", "street", "underpass", "railway", "village", "house"})
        for zone_id, zone in DATA["zones"].items():
            self.assertIn(zone["teleport"]["scene"], {"rental", "district", "house"})
            self.assertIn(zone_id, {"rental", "street", "underpass", "railway", "village", "house"})

    def test_portrait_assets_exist(self):
        ui = (ROOT / "scripts" / "game_ui.gd").read_text(encoding="utf-8")
        paths = set(re.findall(r'res://assets/portraits/[A-Za-z0-9_]+\.jpg', ui))
        self.assertGreaterEqual(len(paths), 10)
        for path in paths:
            self.assertTrue((ROOT / path.removeprefix("res://")).is_file(), path)

    def test_project_entrypoint_exists(self):
        self.assertTrue((ROOT / "project.godot").is_file())
        self.assertTrue((ROOT / "main.tscn").is_file())
        self.assertIn('run/main_scene="res://main.tscn"', (ROOT / "project.godot").read_text())


if __name__ == "__main__":
    unittest.main()
