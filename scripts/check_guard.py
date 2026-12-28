#!/usr/bin/env python3
# python-kind: script
"""Show that the command guard blocks and allows what BLD-7 needs.

Feed commands to the hook command of .claude/settings.json, from a
scratch repository on a branch and one on main. No command is run.

Usage:
    check_guard.py

Exit codes:
    0  every command was judged as expected.
    1  one was not.
"""

import json
import logging
import os
import pathlib
import subprocess
import sys
import tempfile

from guard_cases import ALLOWED
from guard_cases import BLOCKED
from guard_cases import BLOCKED_ON_MAIN

EXIT_OK = 0
EXIT_WRONG = 1
ALLOWED_STATUS = 0
BLOCKED_STATUS = 2
TIMEOUT_SECONDS = 60
PROJECT = pathlib.Path(__file__).resolve().parent.parent
SETTINGS = PROJECT / ".claude" / "settings.json"
ON_BRANCH = "branch"
ON_MAIN = "main"
CONFIG = "-c"

logger = logging.getLogger(__name__)


def clean_environment() -> dict[str, str]:
    """Give the environment without what a Git hook adds to it.

    Returns:
        The environment for the programs this script runs.
    """
    kept = {
        name: value
        for name, value in os.environ.items()
        if not name.startswith("GIT_")
    }
    return kept | {"CLAUDE_PROJECT_DIR": str(PROJECT)}


def make_repository(folder: pathlib.Path, branch: str) -> None:
    """Make a repository on one branch, with a tag.

    Args:
        folder: Where to make it.
        branch: The branch to be on.
    """
    settings = (
        "user.name=planted",
        "user.email=planted@example.invalid",
        "commit.gpgsign=false",
        "tag.gpgsign=false",
        "core.hooksPath=/dev/null",
    )
    git = ["git", "-C", str(folder)]
    for setting in settings:
        git += [CONFIG, setting]
    folder.mkdir(parents=True)
    for arguments in (
        ["init", "--quiet", f"--initial-branch={branch}"],
        ["commit", "--quiet", "--allow-empty", "--message", "planted"],
        ["tag", "planted-tag"],
    ):
        subprocess.run(
            git + arguments,
            env=clean_environment(),
            check=True,
            timeout=TIMEOUT_SECONDS,
        )


def status_of(hook: str, request: str) -> int:
    """Give the hook one request.

    Args:
        hook: The hook command from the settings.
        request: The text on its standard input.

    Returns:
        Its exit status.
    """
    done = subprocess.run(
        ["bash", "-c", hook],
        input=request,
        env=clean_environment(),
        capture_output=True,
        text=True,
        check=False,
        timeout=TIMEOUT_SECONDS,
    )
    return done.returncode


def unexpected(
    hook: str,
    folder: pathlib.Path,
    commands: tuple[str, ...],
    wanted: int,
) -> list[str]:
    """Give the commands the guard did not judge as wanted.

    Args:
        hook: The hook command from the settings.
        folder: The folder the commands would run in.
        commands: The commands.
        wanted: The exit status each must give.

    Returns:
        One line for each that differs.
    """
    wrong = []
    for command in commands:
        request = {"cwd": str(folder), "tool_input": {"command": command}}
        if status_of(hook, json.dumps(request)) != wanted:
            wrong.append(f"expected {wanted} in {folder.name}: {command!r}")
    return wrong


def wrong_cases(hook: str, work: pathlib.Path) -> list[str]:
    """Hold every case against the guard.

    Args:
        hook: The hook command from the settings.
        work: A scratch folder.

    Returns:
        The requests that were not judged as expected.
    """
    make_repository(work / ON_BRANCH, "build")
    make_repository(work / ON_MAIN, ON_MAIN)
    wrong = []
    for commands, name, wanted in (
        (BLOCKED, ON_BRANCH, BLOCKED_STATUS),
        (ALLOWED, ON_BRANCH, ALLOWED_STATUS),
        (BLOCKED_ON_MAIN, ON_MAIN, BLOCKED_STATUS),
    ):
        wrong += unexpected(hook, work / name, commands, wanted)
        print(f"ok    status {wanted} for {len(commands)} commands")
    wrong += [
        f"expected {BLOCKED_STATUS}: {text!r}"
        for text in ("not a request", '{"tool_input": {}}')
        if status_of(hook, text) != BLOCKED_STATUS
    ]
    return wrong


def main() -> int:
    """Run every case.

    Returns:
        The exit code.
    """
    logging.basicConfig(format="%(message)s")
    settings = json.loads(SETTINGS.read_text(encoding="utf-8"))
    hook = settings["hooks"]["PreToolUse"][0]["hooks"][0]["command"]
    with tempfile.TemporaryDirectory() as work:
        wrong = wrong_cases(hook, pathlib.Path(work))
    for line in wrong:
        print(f"FAIL  {line}")
    if wrong:
        return EXIT_WRONG
    print("PASS  guard")
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
