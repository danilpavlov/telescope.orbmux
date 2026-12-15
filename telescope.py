#!/usr/bin/env python3
"""Find an Orbmux thread by workspace/session/thread and open its reader."""

import argparse
import json
import os
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path


def plain(text):
    """Keep control characters out of the terminal and fzf's field separators."""
    return "".join(c if c.isprintable() else " " for c in text)


def address(host, identifier):
    for part in (host, identifier):
        if not re.fullmatch(r"[a-zA-Z0-9._-]{1,100}", part):
            raise ValueError("Invalid host or ID in Orbmux output")
    return f"{host}/{identifier}"


def session_key(row):
    return address(row["session_host"], row["session_id"])


def workspace_index(config):
    path = config.resolve().with_name("workspaces.json")
    try:
        projects = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {}
    except ValueError as exc:
        raise ValueError(f"Cannot read {path} ({exc})") from exc
    if not isinstance(projects, dict):
        raise ValueError(f"Invalid workspace map in {path}")
    index = {}
    for name, sessions in sorted(projects.items()):
        if not isinstance(sessions, list) or not all(isinstance(s, str) for s in sessions):
            raise ValueError(f"Invalid session list in {path}")
        for session in sessions:
            index.setdefault(session, name)
    return index


@dataclass(frozen=True)
class Thread:
    path: str
    session: str
    target: str
    status: str
    online: bool

    @property
    def line(self):
        return f"{self.path}\t{self.status if self.online else 'offline'}\t{self.target}"


def catalog(panels, workspaces):
    # A session owner can rename or archive a session while another orb runs
    # its threads. Resolve the owner's record before reading any thread names.
    sessions = {
        session_key(s): s
        for panel in panels
        for s in panel.get("sessions", [])
        if s["session_host"] == panel["host"]
    }
    online = {p["host"] for p in panels if p["online"]}
    results = {}
    for panel in panels:
        for row in panel["threads"]:
            key = session_key(row)
            session = sessions.get(key, row)
            if row.get("archived") or session.get("archived"):
                continue
            target = address(row["execution_host"], row["thread_id"])
            workspace = workspaces.get(key) or "Unassigned"
            path = plain(f"{workspace}/{session['session_name']}/{row['thread_name']}")
            status = re.sub(r"(?<=[a-z])(?=[A-Z])", " ", row["status"])
            results[target] = Thread(
                path, key, target, plain(status.replace("_", " ").lower()),
                row["execution_host"] in online,
            )
    return sorted(results.values(), key=lambda t: (t.path.casefold(), t.target))


def run(args):
    result = subprocess.run(args, capture_output=True, encoding="utf-8", timeout=15)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or f"{args[0]} exited with {result.returncode}")
    return result.stdout


def tmux_option(name):
    return run(["tmux", "show-options", "-gqv", name]).rstrip("\n")


def settings(args):
    binary = args.orbmux_bin or os.environ.get("ORBMUX_BIN")
    config = args.config or os.environ.get("ORBMUX_CONFIG")
    if args.tmux:
        binary = binary or tmux_option("@orbmux-bin")
        config = config or tmux_option("@orbmux-config")
        if not binary:
            script = tmux_option("@orbmux-script")
            if script:
                release = Path(script).expanduser().parent.parent / "target/release/orbmux"
                if release.is_file():
                    binary = str(release)
    home = os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config"
    config = Path(config or Path(home) / "orbmux/orb.json").expanduser().absolute()
    return [os.path.expanduser(binary or "orbmux"), "-c", str(config)], config


def load(command, config):
    panels = json.loads(run([*command, "hosts", "--all"]))
    try:
        return catalog(panels, workspace_index(config))
    except (AttributeError, KeyError, TypeError) as exc:
        raise ValueError(f"Unexpected Orbmux catalog ({exc})") from exc


def search(rows, query, notice, listing=False):
    args = [
        "fzf", "--delimiter=\t", "--nth=1", "--scheme=path", "-i", "--no-multi",
    ]
    if listing:
        args.append(f"--filter={query}")
    else:
        args.extend([
            "--layout=reverse", "--border=rounded", "--cycle",
            "--prompt=Find sessions › ", f"--query={query}",
            "--bind=ctrl-n:down,ctrl-p:up,ctrl-u:clear-query",
            "--expect=ctrl-r", "--print-query",
            "--header=" + notice + "   Enter open   Ctrl-R refresh   Esc cancel",
        ])
    # A user's global fzf preview, output flags or bindings could change the
    # selection protocol. Only send the display rows, never raw orb responses.
    env = os.environ.copy()
    for name in ("FZF_DEFAULT_OPTS", "FZF_DEFAULT_OPTS_FILE"):
        env.pop(name, None)
    result = subprocess.run(
        args, input="".join(row.line + "\n" for row in rows),
        stdout=subprocess.PIPE, encoding="utf-8", env=env,
    )
    if result.returncode == 130:
        return []
    if result.returncode not in (0, 1):
        raise RuntimeError(f"fzf exited with {result.returncode}")
    return result.stdout.splitlines()


def pick(command, config, query):
    notice = "workspace/session/thread"
    rows = load(command, config)
    while True:
        if not rows:
            raise RuntimeError("No active Orbmux threads")
        output = search(rows, query, notice)
        if len(output) < 2:
            return None
        query, key = output[:2]
        if key == "ctrl-r":
            rows = load(command, config)
            notice = "workspace/session/thread"
            continue
        if len(output) != 3:
            return None
        chosen = next((row for row in rows if row.line == output[2]), None)
        if chosen is None:
            raise ValueError("Unknown picker selection")
        # Recheck the stable IDs, never interpret a label as an address.
        rows = load(command, config)
        current = next((row for row in rows if row.target == chosen.target
                        and row.session == chosen.session), None)
        if current is None:
            notice = "Thread no longer active"
        elif not current.online:
            notice = f"{current.target.split('/')[0]} is offline"
        else:
            return current


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-c", "--config", help="path to orb.json")
    parser.add_argument("--orbmux-bin", help="path to the Orbmux executable")
    parser.add_argument("-q", "--query", default="", help="initial fuzzy search")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--list", action="store_true", help="print matching rows and exit")
    mode.add_argument("--print", action="store_true", help="print the chosen host/thread ID")
    mode.add_argument("--tmux", action="store_true", help=argparse.SUPPRESS)
    args = parser.parse_args()
    command, config = settings(args)
    run([*command, "start"])
    if args.list:
        for line in search(load(command, config), args.query, "", listing=True):
            print(line)
        return
    row = pick(command, config, args.query)
    if not row:
        return
    if args.print:
        print(row.target)
        return
    reader = [*command, f"--thread={row.target}", "dashboard"]
    if args.tmux:
        # A popup has no TMUX_PANE. Its TMUX value ends in the session ID.
        session = os.environ.get("TMUX", "").rpartition(",")[2]
        if not session.isdecimal():
            raise RuntimeError("Missing tmux session")
        reader = ["tmux", "new-window", "-t", f"${session}:", *reader]
    os.execvp(reader[0], reader)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit(130)
    except (OSError, RuntimeError, ValueError, subprocess.TimeoutExpired) as error:
        sys.exit("telescope.orbmux: " + plain(str(error)))
