"""Use a private tmux server and a disposable orb. Never touch the user's sessions."""
import json
import os
from pathlib import Path
import pty
import select
import shlex
import shutil
import socket
import subprocess
import tempfile
import termios
import time
import unittest


ROOT = Path(__file__).resolve().parents[1]
ORB = os.environ.get("ORBMUX_BIN") or shutil.which("orbmux")


def wait_for(check):
    deadline = time.monotonic() + 6
    while time.monotonic() < deadline:
        if check():
            return
        time.sleep(0.03)
    raise AssertionError(f"Timed out waiting for {check}")


@unittest.skipUnless(ORB and shutil.which("tmux") and shutil.which("fzf"),
                     "requires ORBMUX_BIN or orbmux on PATH, tmux and fzf")
class TerminalTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        directory = Path(tmp.name)
        self.env = {**os.environ, "HOME": tmp.name, "TERM": "xterm-256color",
                    "XDG_CONFIG_HOME": tmp.name, "XDG_DATA_HOME": tmp.name,
                    "XDG_STATE_HOME": tmp.name}
        for key in ("TMUX", "TMUX_PANE", "ORBMUX_BIN", "ORBMUX_CONFIG"):
            self.env.pop(key, None)
        self.tmux = ["tmux", "-S", str(directory / "terminal.sock")]
        self.config = directory / "orb config.json"
        self.picker = [str(ROOT / "telescope.py"), "-c", str(self.config), "--orbmux-bin", ORB]
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        self.config.write_text(json.dumps({
            "thread": "home/default", "listen": f"127.0.0.1:{port}",
            "control_token": "fixture-local-only", "workspace": tmp.name,
            "worker": ["/bin/false"],
        }))
        orb = [ORB, "-c", str(self.config)]
        server = subprocess.Popen([*orb, "serve"], env=self.env, stdout=subprocess.DEVNULL,
                                  stderr=subprocess.DEVNULL)
        self.addCleanup(server.wait, timeout=5)
        self.addCleanup(server.terminate)
        wait_for(lambda: subprocess.run([*orb, "hosts"], env=self.env,
                                        capture_output=True).returncode == 0)
        subprocess.check_output([*orb, "create-session", "home/auth", "OAuth"], env=self.env)
        subprocess.check_output([*orb, "park", "Chosen thread draft", "--name", "Callback",
                                 "--session", "home/auth"], env=self.env)
        (directory / "workspaces.json").write_text('{"Atlas":["home/auth"]}')
        self.tm("-f", "/dev/null", "new-session", "-d", "-x", "110", "-y", "32",
                "-s", "test", "/bin/sh")
        self.addCleanup(self.tm, "kill-server")

    def tm(self, *args):
        return subprocess.check_output([*self.tmux, *args], env=self.env, text=True).strip()

    def screen(self, text):
        try:
            wait_for(lambda: text in self.tm("capture-pane", "-p"))
        except AssertionError:
            self.fail(f"Missing {text!r} in\n{self.tm('capture-pane', '-p')}")

    def test_standalone(self):
        self.tm("new-window", *self.picker)
        self.screen("Atlas/OAuth/Callback")
        self.tm("send-keys", "atl/oa/clbk", "Enter")
        self.screen("Chosen thread draft")

    def test_list_refresh_and_print(self):
        output = subprocess.check_output([*self.picker, "--list", "-q", "CLBK"],
                                         env=self.env, text=True)
        self.assertEqual(len(output.splitlines()), 1)
        path, status, target = output.strip().split("\t")
        self.assertEqual((path, status), ("Atlas/OAuth/Callback", "parked"))
        self.assertTrue(target.startswith("home/"))
        selected = self.config.with_name("selection.txt")
        command = shlex.join([*self.picker, "--print", "-q", "clbk"])
        self.tm("new-window", f"{command} > {shlex.quote(str(selected))}")
        self.screen(path)
        self.config.with_name("workspaces.json").write_text('{"New":["home/auth"]}')
        self.tm("send-keys", "C-r")
        self.screen("New/OAuth/Callback")
        self.screen("clbk")
        self.tm("send-keys", "Enter")
        wait_for(lambda: self.tm("display-message", "-p", "#{session_windows}") == "1")
        self.assertEqual(selected.read_text(), target + "\n")

    def test_manual_install_with_custom_key_keeps_space_binding(self):
        plugin = Path(self.env["HOME"], "github", "telescope.orbmux")
        plugin.parent.mkdir()
        plugin.symlink_to(ROOT, target_is_directory=True)
        config = self.config.with_name("tmux.conf")
        config.write_text(
            "set -g @telescope-orbmux-key 'f'\n"
            "run-shell '\"$HOME/github/telescope.orbmux/telescope.tmux\"'\n"
        )
        self.tm("source-file", str(config))
        self.assertIn("next-layout", self.tm("list-keys", "-T", "prefix", "Space"))
        self.assertIn("telescope.py", self.tm("list-keys", "-T", "prefix", "f"))

    def test_prefix_space_popup_and_cancel(self):
        self.tm("rename-session", "-t", "test", "unrelated")
        self.tm("new-session", "-d", "-s", "test", "/bin/sh")
        self.tm("set", "-g", "prefix", "C-a")
        self.tm("set", "-g", "@orbmux-config", str(self.config))
        self.tm("set", "-g", "@orbmux-bin", ORB)
        self.tm("run-shell", shlex.quote(str(ROOT / "telescope.tmux")))
        master, slave = pty.openpty()
        self.addCleanup(os.close, master)
        self.addCleanup(os.close, slave)
        termios.tcsetwinsize(slave, (32, 110))
        client = subprocess.Popen([*self.tmux, "attach", "-t", "test"], env=self.env,
                                  stdin=slave, stdout=slave, stderr=slave)
        self.addCleanup(client.wait, timeout=5)
        self.addCleanup(client.terminate)
        wait_for(lambda: self.tm("list-clients"))

        def popup():
            os.write(master, b"\x01 ")
            output = bytearray()
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline:
                if select.select([master], [], [], 0.1)[0]:
                    output.extend(os.read(master, 16384))
                    if b"Atlas/OAuth/Callback" in output:
                        return
            self.fail(f"No picker in attached terminal: {bytes(output[-900:])!r}")

        popup()
        os.write(master, b"\x1b")
        time.sleep(0.3)
        self.assertEqual(self.tm("display-message", "-p", "#{session_windows}"), "1")
        popup()
        os.write(master, b"atl/oa/clbk\r")
        self.screen("Chosen thread draft")
        self.assertEqual(self.tm("display-message", "-p", "#{session_windows}"), "2")
        self.assertEqual(len(self.tm("list-windows", "-t", "unrelated").splitlines()), 1)
