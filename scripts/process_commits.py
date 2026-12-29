# python-kind: library
"""PRC-5, PRC-6 and PRC-8: what each commit holds, and its history."""

__all__ = ["check_checked", "check_formed", "check_history"]

import json
import pathlib
import re

from process_base import Commit
from process_base import file_at
from process_base import Result
from process_base import run_git
from process_records import Row

MOST_RUST = 400
CITED = re.compile(r"\b[Cc]ommits? ([0-9a-f]{7,40})\b")
MESSAGE_PARTS = (
    ("requirement IDs", re.compile(r"^Requirements: .*\b[A-Z]+-\d", re.M)),
    ("why it changed", re.compile(r"^Why: ", re.M)),
    ("how it was verified", re.compile(r"^Verifi(?:ed|cation): ", re.M)),
)
REWRITES = ("force_push", "branch_deletion")
VERDICTS = ("scripts", "validation", "verification")


def message_problems(commit: Commit, known: set[str]) -> list[str]:
    """Judge a commit message against REV-3.

    Args:
        commit: The commit.
        known: The planned tickets.

    Returns:
        What it lacks.
    """
    problems = []
    if commit.ticket() not in known:
        problems.append("names no planned ticket")
    problems += [
        f"does not say {name}"
        for name, pattern in MESSAGE_PARTS
        if not pattern.search(commit.message)
    ]
    return problems


def has_tests(repository: pathlib.Path, commit: Commit) -> bool:
    """Tell whether a commit that changes Rust holds a test or proof.

    Args:
        repository: The repository.
        commit: The commit.

    Returns:
        True if it changes a test, a proof or a file with tests.
    """
    if any(
        "/tests/" in path or path.startswith("proofs/")
        for path in commit.changes
    ):
        return True
    return any(
        "#[cfg(test)]" in file_at(repository, commit.full, path)
        for path in commit.rust()
    )


def content_problems(repository: pathlib.Path, commit: Commit) -> list[str]:
    """Judge what a commit holds against REV-1 and REV-2.

    Args:
        repository: The repository.
        commit: The commit.

    Returns:
        What is wrong.
    """
    problems = []
    # No generated Rust is committed: every Rust file is hand-written.
    lines = sum(
        count
        for path, count in commit.changes.items()
        if path.endswith(".rs")
    )
    if lines > MOST_RUST:
        problems.append(f"changes {lines} lines of Rust (REV-1)")
    if "TRACE.md" not in commit.changes:
        problems.append("does not update TRACE.md")
    if commit.rust() and not has_tests(repository, commit):
        problems.append("changes Rust with no test or proof")
    return problems


def check_formed(
    repository: pathlib.Path,
    commits: list[Commit],
    known: set[str],
    *,
    pending: bool,
) -> Result:
    """PRC-6: each commit names its ticket and requirements.

    Args:
        repository: The repository.
        commits: The history, oldest first.
        known: The planned tickets.
        pending: Whether the newest commit has no message yet.

    Returns:
        The result.
    """
    result = Result("PRC-6")
    first = {}
    for index, commit in enumerate(commits):
        problems = content_problems(repository, commit)
        if pending and index == len(commits) - 1:
            result.limits.append(
                "the message of the commit being made is not known yet"
            )
        else:
            problems += message_problems(commit, known)
            ticket = commit.ticket()
            earlier = first.setdefault(ticket, commit.short())
            if ticket and earlier != commit.short():
                problems.append(f"is another commit for {ticket} ({earlier})")
        if problems:
            result.fail(commit.short(), "; ".join(problems))
    result.limits.append("whether the tests are the right ones is not judged")
    return result


def verdict_passes(path: pathlib.Path) -> bool:
    """Read one saved verdict.

    Args:
        path: The record of a commit.

    Returns:
        True if the scripts and both agents passed.
    """
    if not path.is_file():
        return False
    record = json.loads(path.read_text(encoding="utf-8"))
    return all(record.get(name) == "pass" for name in VERDICTS)


def check_checked(
    commits: list[Commit],
    verdicts: pathlib.Path,
    *,
    pending: bool,
    over: bool,
) -> Result:
    """PRC-5: every commit has passing scripts and both verdicts.

    Args:
        commits: The history, oldest first.
        verdicts: The folder of records, one for each commit ID.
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
            result.gaps.append(f"{missing} (AS-04a2)")
        return result
    for commit in commits[:-1] if pending else commits:
        if not verdict_passes(verdicts / f"{commit.full}.json"):
            result.fail(commit.short(), "no passing results and verdicts")
    result.limits.append("a saved record shows what was recorded (PRC-10)")
    return result


def cited_commits(repository: pathlib.Path, rows: list[Row]) -> Result:
    """Require each commit ID in the log to be part of the history.

    Args:
        repository: The repository.
        rows: The ticket log.

    Returns:
        The result.
    """
    result = Result("PRC-8")
    for row in rows:
        text = f"{row.reason} {row.notes}"
        for cited in CITED.findall(text):
            command = ("merge-base", "--is-ancestor", cited, "HEAD")
            if run_git(repository, *command)[0] != 0:
                result.fail(cited, f"{row.ticket} cites it; not in history")
        if "amended" in text.lower():
            result.fail(
                f"{row.ticket}@{row.time}", "the log records a rewrite"
            )
    return result


def check_history(
    repository: pathlib.Path,
    rows: list[Row],
    activity: pathlib.Path | None,
) -> Result:
    """PRC-8: nothing was rewritten and recorded IDs exist.

    Args:
        repository: The repository.
        rows: The ticket log.
        activity: GitHub's repository activity, saved as JSON.

    Returns:
        The result.
    """
    result = cited_commits(repository, rows)
    shallow = run_git(repository, "rev-parse", "--is-shallow-repository")
    if shallow[1].strip() != "false":
        result.fail("shallow", "the clone does not hold the whole history")
    if activity is None:
        result.gaps.append(
            "no server record was given, so a force push cannot be ruled out"
        )
        return result
    for event in json.loads(activity.read_text(encoding="utf-8")):
        if event["activity_type"] in REWRITES:
            result.fail(event["after"][:7], event["activity_type"])
    result.limits.append("a squash before the first push leaves no trace")
    return result
