#!/usr/bin/env python3
# python-kind: script
"""Block a builder command that would merge or change settings (BLD-7).

Claude Code runs this before each command, with the request as JSON on
standard input. It matches words, so it is a barrier and not proof.

Usage:
    guard_command.py

Exit codes:
    0  the command is allowed.
    2  the command is blocked, or the request cannot be read.
"""

import json
import logging
import pathlib
import re
import sys

from guard_git import judge_git
from guard_git import Session
from guard_hub import judge_gh
from guard_hub import judge_web
from guard_shell import simple_commands

EXIT_ALLOWED = 0
EXIT_BLOCKED = 2
PROTECTED_PATHS = ("stat-calcs-owner", "stat-calcs-model")
# Words that may stand before the program that is run.
LEADING = frozenset(
    {"if", "then", "else", "elif", "do", "while", "until", "time", "!"}
    | {"{", "}", "env", "command", "nohup", "exec"}
)
WRAPPERS = frozenset(
    {"nice", "xargs", "timeout", "stdbuf", "builtin", "caffeinate"}
)
ASSIGNMENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*=")
WRAPPER_ARGUMENT = re.compile(r"-.*|[0-9]+[smhd]?|\{\}")

logger = logging.getLogger(__name__)


def judge(command: str, folder: pathlib.Path) -> str | None:
    """Judge a whole command line.

    Args:
        command: The command line.
        folder: The folder it runs in.

    Returns:
        Why it is blocked, or None when it is allowed.

    Raises:
        ValueError: The command line cannot be read.
    """
    session = Session(folder)
    for words in simple_commands(command):
        reason = _judge_words(words, session)
        if reason:
            return reason
    return None


# Judge one simple command.
def _judge_words(words: list[str], session: Session) -> str | None:
    reasons = (_judge_word(word) for word in words)
    reason = next((found for found in reasons if found), None)
    program = _program(words)
    if reason or not program:
        return reason
    return _judge_program(program[0].rsplit("/", 1)[-1], program[1:], session)


# Judge one word, whatever program it is given to.
def _judge_word(word: str) -> str | None:
    if any(path in word for path in PROTECTED_PATHS):
        return f"it names a protected path: {word}"
    if word.lower().startswith("git_config") and "hookspath" in word.lower():
        return "it moves the hooks"
    return None


# Judge one program and its arguments.
def _judge_program(
    name: str, rest: list[str], session: Session
) -> str | None:
    if name == "sudo":
        return "it uses sudo"
    if name == "git":
        return judge_git(rest, session)
    if name == "gh":
        return judge_gh(rest)
    return judge_web(rest) if name in ("curl", "wget") else None


# Say whether a word only leads to the program.
def _stands_before(word: str, *, wrapped: bool) -> bool:
    if word in LEADING or ASSIGNMENT.match(word):
        return True
    return wrapped and WRAPPER_ARGUMENT.fullmatch(word) is not None


# Drop what stands before the program that a command runs.
def _program(words: list[str]) -> list[str]:
    wrapped = False
    for index, word in enumerate(words):
        if word.rsplit("/", 1)[-1] in WRAPPERS:
            wrapped = True
        elif not _stands_before(word, wrapped=wrapped):
            return words[index:]
    return []


def main() -> int:
    """Read one request and judge it.

    Returns:
        The exit code.
    """
    logging.basicConfig(format="%(message)s")
    try:
        payload = json.load(sys.stdin)
        folder = pathlib.Path(payload.get("cwd") or ".")
        reason = judge(payload["tool_input"]["command"], folder)
    except (ValueError, KeyError, TypeError, AttributeError, OSError):
        logger.exception("BLOCKED: the command cannot be read (BLD-7)")
        return EXIT_BLOCKED
    if reason:
        logger.error("BLOCKED: %s. Only the owner does this (BLD-7)", reason)
        return EXIT_BLOCKED
    return EXIT_ALLOWED


if __name__ == "__main__":
    sys.exit(main())
