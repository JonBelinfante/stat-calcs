# python-kind: library
"""PRC-5: every commit has passing scripts and both agents' verdicts."""

__all__ = ["check_checked"]

import dataclasses
import pathlib
import typing

from process_base import Commit
from process_base import Result
from verdict_digest import digest_of
from verdict_digest import entries
from verdict_digest import lineage
from verdict_digest import message_hash
from verdict_digest import REQUIRED_RULES
from verdict_digest import rules_of
from verdict_record import Expected
from verdict_record import read_record
from verdict_record import record_problems

ENCODING = "utf-8"


class Named(typing.NamedTuple):
    """One commit and what names its record.

    Attributes:
        commit: The commit.
        files: Every file of its tree.
        expected: Its digest and parents.
    """

    commit: Commit
    files: dict[str, str]
    expected: Expected


def judge_commit(
    repository: pathlib.Path,
    named: Named,
    path: pathlib.Path,
) -> list[str]:
    """Judge the record of one commit.

    Args:
        repository: The repository.
        named: The commit.
        path: Its record, which exists.

    Returns:
        What is wrong.
    """
    text = path.read_text(encoding=ENCODING, errors="replace")
    record = read_record(text)
    rules = record.get("rules")
    paths = set(REQUIRED_RULES)
    paths |= set(rules) if isinstance(rules, dict) else set()
    whole = dataclasses.replace(
        named.expected,
        message=message_hash(repository, named.commit.message),
        rules=rules_of(named.files, paths),
    )
    return record_problems(record, whole)


def named_commits(
    repository: pathlib.Path, commits: list[Commit]
) -> list[Named]:
    """Give each commit's digest and parents.

    Args:
        repository: The repository.
        commits: The history.

    Returns:
        Each commit with what is known of its record.
    """
    above = lineage(repository)
    named = []
    for commit in commits:
        parents = above[commit.full]
        files = entries(repository, commit.full)
        expected = Expected(digest_of(files, parents), parents, "", {})
        named.append(Named(commit, files, expected))
    return named


def judge_history(
    repository: pathlib.Path,
    named: list[Named],
    verdicts: pathlib.Path,
    result: Result,
    *,
    over: bool,
) -> None:
    """Judge the record of each commit that must have one.

    A record that is there must pass. A missing one cannot be checked
    until AS-04a is Done, and fails from then on (BLD-6).

    Args:
        repository: The repository.
        named: Each commit with what is known of its record.
        verdicts: The folder of records.
        result: Where to put what is found.
        over: Whether the start-up rule of BLD-6 has ended.
    """
    without = 0
    for one in named:
        commit = one.commit
        path = verdicts / f"{one.expected.digest}.json"
        if path.is_file():
            problems = judge_commit(repository, one, path)
            if problems:
                result.fail(commit.short(), "; ".join(problems))
        elif over:
            result.fail(commit.short(), "no passing results and verdicts")
        else:
            without += 1
    if without:
        result.gaps.append(f"{without} commits have no record yet (BLD-6)")


def check_checked(
    repository: pathlib.Path,
    commits: list[Commit],
    verdicts: pathlib.Path,
    *,
    pending: bool,
    over: bool,
) -> Result:
    """PRC-5: every commit has passing scripts and both verdicts.

    Args:
        repository: The repository.
        commits: The history, oldest first.
        verdicts: The folder of records, named by digest.
        pending: Whether the newest commit is still being made.
        over: Whether the start-up rule of BLD-6 has ended.

    Returns:
        The result.
    """
    result = Result("PRC-5")
    if not verdicts.is_dir():
        missing = "no script results or agent verdicts are saved"
        if over:
            result.fail("store", missing)
        else:
            result.gaps.append(missing)
        return result
    named = named_commits(repository, commits)
    judged = named[:-1] if pending else named
    judge_history(repository, judged, verdicts, result, over=over)
    known = {f"{one.expected.digest}.json" for one in named}
    for path in sorted(verdicts.iterdir()):
        if path.name not in known:
            result.fail(path.name, "is in the record folder for no commit")
    result.limits.append("a saved record shows what was recorded (PRC-10)")
    return result
