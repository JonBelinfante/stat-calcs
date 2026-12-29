#!/usr/bin/env python3
# python-kind: script
"""Refuse a commit that has no passing verdict record.

`commit` checks the checkout of the commit being made: its record, and
that the record folder gained nothing else. `message` checks the staged
record against the message file Git gives the commit-msg hook. `pushed`
requires a passing record for each commit named, in the checkout of the
newest one. None of them calls a model.

Usage:
    verdict_check.py commit --repo DIR
    verdict_check.py message --repo DIR FILE
    verdict_check.py pushed --repo DIR [COMMIT ...]

Exit codes:
    0  the record passes.
    1  there is none, or it does not.
"""

import argparse
from collections.abc import Sequence
import logging
import pathlib
import sys

from process_base import file_at
from verdict_digest import digest_of
from verdict_digest import entries
from verdict_digest import git_output
from verdict_digest import in_folder
from verdict_digest import index_state
from verdict_digest import message_hash
from verdict_digest import parents
from verdict_digest import record_path
from verdict_digest import REQUIRED_RULES
from verdict_digest import rules_of
from verdict_record import Expected
from verdict_record import read_record
from verdict_record import record_problems

EXIT_OK = 0
EXIT_REFUSED = 1
ENCODING = "utf-8"
NEWEST = "HEAD"


def record_files(repository: pathlib.Path, tree: str) -> dict[str, str]:
    """List the record folder of a tree.

    Args:
        repository: The repository.
        tree: A tree or commit.

    Returns:
        The mode, type and object ID of each path in the folder.
    """
    found = entries(repository, tree)
    return {path: what for path, what in found.items() if in_folder(path)}


def folder_problems(
    repository: pathlib.Path, tree: str, above: list[str], own: str
) -> list[str]:
    """Require the record folder to gain only this commit's record.

    Args:
        repository: The repository.
        tree: The tree being committed.
        above: Its parents.
        own: The path of its record.

    Returns:
        What else was added, changed or removed.
    """
    now = record_files(repository, tree)
    before = [record_files(repository, parent) for parent in above]
    problems = [
        f"{path} is added or changed in the record folder"
        for path, what in now.items()
        if path != own and all(old.get(path) != what for old in before)
    ]
    return problems + [
        f"{path} is removed from the record folder"
        for path in before[0]
        if path not in now
    ]


def named_rules(
    files: dict[str, str], record: dict[str, object]
) -> dict[str, str]:
    """Give the checksums a record must hold.

    Args:
        files: Every file of the tree.
        record: The record, for the rule files it names.

    Returns:
        The checksum of each.
    """
    named = record.get("rules")
    paths = set(REQUIRED_RULES)
    paths |= set(named) if isinstance(named, dict) else set()
    return rules_of(files, paths)


def check(
    repository: pathlib.Path, tree: str, above: list[str], message: str
) -> list[str]:
    """Check the record of a commit being made.

    Args:
        repository: The repository.
        tree: The tree, or the commit that stands for it.
        above: Its parents.
        message: The checksum of its message, or nothing.

    Returns:
        What is wrong.
    """
    files = entries(repository, tree)
    name = digest_of(files, above)
    path = record_path(name)
    text = file_at(repository, tree, path)
    if not text:
        return [f"there is no {path}: run scripts/judge.sh on what is staged"]
    record = read_record(text)
    expected = Expected(name, above, message, named_rules(files, record))
    problems = record_problems(record, expected)
    return problems + folder_problems(repository, tree, above, path)


def pushed(repository: pathlib.Path, commits: list[str]) -> list[str]:
    """Require a passing record for each commit being pushed (AGT-5).

    Args:
        repository: A checkout of the newest commit being pushed.
        commits: The full IDs of the commits.

    Returns:
        What is wrong.
    """
    problems = []
    for commit in commits:
        above = parents(repository, commit)
        files = entries(repository, commit)
        path = record_path(digest_of(files, above))
        text = file_at(repository, NEWEST, path)
        if not text:
            problems.append(f"{commit} has no saved verdict")
            continue
        record = read_record(text)
        command = ("log", "-1", "--format=%B", commit)
        message = git_output(repository, *command)
        checksum = message_hash(repository, message)
        rules = named_rules(files, record)
        expected = Expected(digest_of(files, above), above, checksum, rules)
        problems += [
            f"{commit}: {one}" for one in record_problems(record, expected)
        ]
    return problems


def parse_arguments(argv: Sequence[str]) -> argparse.Namespace:
    """Read the command line.

    Args:
        argv: The arguments after the program name.

    Returns:
        The options.
    """
    parser = argparse.ArgumentParser(description="Check a verdict record.")
    parser.add_argument("what", choices=("commit", "message", "pushed"))
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("names", nargs="*")
    return parser.parse_args(argv)


def problems_of(arguments: argparse.Namespace) -> list[str]:
    """Run the check asked for.

    Args:
        arguments: The options.

    Returns:
        What is wrong.

    Raises:
        ValueError: If no message file is given to `message`.
    """
    repository = arguments.repo.resolve()
    if arguments.what == "pushed":
        return pushed(repository, arguments.names)
    if arguments.what == "commit":
        above = parents(repository, NEWEST)
        return check(repository, NEWEST, above, "")
    if len(arguments.names) != 1:
        reason = "message needs a file"
        raise ValueError(reason)
    message = pathlib.Path(arguments.names[0]).read_text(encoding=ENCODING)
    tree, above = index_state(repository)
    checksum = message_hash(repository, message)
    return check(repository, tree, above, checksum)


def main(argv: Sequence[str] | None = None) -> int:
    """Check and report.

    Args:
        argv: The arguments after the program name.

    Returns:
        The exit code.
    """
    arguments = parse_arguments(sys.argv[1:] if argv is None else argv)
    logging.basicConfig(format="%(message)s")
    try:
        problems = problems_of(arguments)
    except (OSError, RuntimeError, ValueError):
        logging.getLogger(__name__).exception("FAIL  verdict record")
        return EXIT_REFUSED
    for problem in problems:
        print(f"FAIL  verdict record: {problem}")
    if problems:
        return EXIT_REFUSED
    print(f"ok    verdict record: {arguments.what}")
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
