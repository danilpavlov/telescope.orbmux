import json
import os
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

import telescope


def panels():
    thread = dict(session_host="home", session_id="oauth", session_name="Old",
                  execution_host="dev", thread_id="one", thread_name="Callback",
                  status="waiting_for_you")
    owner = dict(session_host="home", session_id="oauth", session_name="OAuth")
    return [
        dict(host="dev", online=True, threads=[thread]),
        dict(host="home", online=True, sessions=[owner], threads=[]),
    ]


class CatalogTests(unittest.TestCase):
    def test_owner_names_and_workspace_survive_session_rename(self):
        data = panels()
        data[1]["threads"].append(dict(data[0]["threads"][0], execution_host="home"))
        rows = telescope.catalog(data, {"home/oauth": "Atlas"})
        self.assertEqual([r.path for r in rows], ["Atlas/OAuth/Callback"] * 2)
        self.assertEqual([r.target for r in rows], ["dev/one", "home/one"])
        self.assertEqual(rows[0].status, "waiting for you")

    def test_archives_and_repeated_rows(self):
        data = panels()
        data[0]["threads"] *= 2
        self.assertEqual(len(telescope.catalog(data, {})), 1)
        data[0]["threads"][0]["archived"] = True
        self.assertEqual(telescope.catalog(data, {}), [])
        data[0]["threads"][0]["archived"] = False
        data[1]["sessions"][0]["archived"] = True
        self.assertEqual(telescope.catalog(data, {}), [])

    def test_only_plain_labels_status_and_target_reach_fzf(self):
        data = panels()
        data[0]["threads"][0].update(thread_name="東京\nx\ty\x1b", activity="sensitive")
        data[0]["online"] = False
        row, = telescope.catalog(data, {})
        self.assertEqual(row.line, "Unassigned/OAuth/東京 x y \toffline\tdev/one")

    def test_workspace_file_beside_canonical_config(self):
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp, "actual", "config.json")
            target.parent.mkdir()
            target.touch()
            config = Path(tmp, "link.json")
            config.symlink_to(target)
            self.assertEqual(telescope.workspace_index(config), {})
            path = target.with_name("workspaces.json")
            path.write_text(json.dumps({"Atlas": ["home/oauth"]}))
            self.assertEqual(telescope.workspace_index(config), {"home/oauth": "Atlas"})
            path.write_text('{"Atlas":"home/oauth"}')
            with self.assertRaises(ValueError):
                telescope.workspace_index(config)

    @unittest.skipUnless(shutil.which("fzf"), "requires fzf")
    def test_paths_are_fuzzy_and_metadata_is_not_searchable(self):
        rows = telescope.catalog(panels(), {"home/oauth": "Atlas"})
        with patch.dict(os.environ, {"FZF_DEFAULT_OPTS": "--print-query"}):
            for query in ("ATL/OA/CLBK", "callback atl"):
                self.assertEqual(telescope.search(rows, query, "", True), [rows[0].line])
            self.assertEqual(telescope.search(rows, "dev/one", "", True), [])

    @patch("telescope.search")
    @patch("telescope.load")
    def test_offline_and_stale_choices_do_not_open_a_different_thread(self, load, search):
        data = panels()
        online = telescope.catalog(data, {})
        data[0]["online"] = False
        offline = telescope.catalog(data, {})
        data[0]["online"] = True
        data[0]["threads"][0]["thread_id"] = "two"
        replacement = telescope.catalog(data, {})
        load.side_effect = [online, offline, replacement, replacement]
        search.side_effect = [
            ["cb", "", online[0].line], ["cb", "", offline[0].line],
            ["cb", "ctrl-r"], [],
        ]
        self.assertIsNone(telescope.pick([], None, ""))
        self.assertEqual(search.call_args_list[1].args[1:], ("cb", "dev is offline"))
        self.assertIn("no longer active", search.call_args_list[2].args[2])
