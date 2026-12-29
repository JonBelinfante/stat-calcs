#!/usr/bin/env python3
# python-kind: script
"""Run the lifecycle guardrails PRC-1 to PRC-9 on a repository.

Each result is PASS, FAIL or NOT CHECKABLE YET. In hook mode a finding
stops a commit or push unless a row of DEVIATIONS.md quotes its key.
Once AS-04a is Done, only a row that Jon accepted does so. In release
mode anything but PASS is NOT DONE: an accepted departure satisfies
PRC-9 and does not turn another check's FAIL into a PASS.

Usage:
    check_process.py [--mode hook|release] [--pending] [--repo DIR]
        [--verdicts DIR] [--activity FILE]

Exit codes:
    0  nothing blocks (hook), or every check passed (release).
    1  a finding blocks, or the process is NOT DONE.
    2  the records could not be read.
"""

import argparse
from collections.abc import Sequence
import logging
import pathlib
import sys

from process_base import Finding
from process_base import history
from process_base import Result
from process_commits import check_formed
from process_commits import check_history
from process_plan import tickets
from process_records import Departure
from process_records import departures
from process_records import log_rows
from process_records import startup_over
from process_stages import check_model
from process_stages import check_stages
from process_tickets import check_departures
from process_tickets import check_order
from process_tickets import check_risks
from process_tickets import check_workflow
from process_verdicts import check_checked

EXIT_OK = 0
EXIT_FAILED = 1
EXIT_UNREADABLE = 2
HOOK = "hook"
RELEASE = "release"

logger = logging.getLogger(__name__)


def parse_arguments(argv: Sequence[str]) -> argparse.Namespace:
    """Read the command line.

    Args:
        argv: The arguments after the program name.

    Returns:
        The options.
    """
    parser = argparse.ArgumentParser(description="Lifecycle guardrails.")
    parser.add_argument("--mode", choices=(HOOK, RELEASE), default=HOOK)
    parser.add_argument("--pending", action="store_true")
    parser.add_argument("--repo", type=pathlib.Path, default=".")
    parser.add_argument("--verdicts", type=pathlib.Path)
    parser.add_argument("--activity", type=pathlib.Path)
    return parser.parse_args(argv)


def run_checks(arguments: argparse.Namespace) -> list[Result]:
    """Run the nine checks.

    Args:
        arguments: The options.

    Returns:
        Their results, PRC-1 first.
    """
    repository = arguments.repo.resolve()
    commits = history(repository)
    rows = log_rows(repository)
    planned = tickets(repository)
    found = departures(repository)
    pending = arguments.pending
    verdicts = arguments.verdicts or repository / "records" / "verdicts"
    committed = {commit.ticket() for commit in commits} - {""}
    release = arguments.mode == RELEASE
    return [
        check_stages(commits, planned),
        check_risks(rows, planned),
        check_order(rows, planned, {row.number for row in found}),
        check_workflow(rows, committed, release=release),
        check_checked(
            repository,
            commits,
            verdicts,
            pending=pending,
            over=startup_over(rows),
        ),
        check_formed(repository, commits, set(planned), pending=pending),
        check_model(commits, planned),
        check_history(repository, rows, arguments.activity),
        check_departures(found),
    ]


def naming(finding: Finding, found: list[Departure]) -> list[Departure]:
    """Find the departures that record a finding.

    Args:
        finding: The breach.
        found: The rows of DEVIATIONS.md.

    Returns:
        Those quoting its key, or for PRC-9 the row itself.
    """
    return [
        row
        for row in found
        if finding.key in row.keys or finding.key == f"PRC-9 {row.number}"
    ]


def describe(rows: list[Departure]) -> str:
    """Say how a finding is recorded.

    Args:
        rows: The departures that record it.

    Returns:
        A short note.
    """
    if not rows:
        return "not recorded"
    notes = [
        f"{row.number}, {'accepted' if row.accepted() else 'not accepted'}"
        for row in rows
    ]
    return "; ".join(notes)


def report(
    results: list[Result],
    found: list[Departure],
    *,
    over: bool,
) -> int:
    """Print every result and count what blocks a commit.

    Args:
        results: The checks.
        found: The departures.
        over: Whether the start-up rule of BLD-6 has ended.

    Returns:
        The number of findings that block in hook mode.
    """
    blocking = 0
    for result in results:
        print(f"{result.status()}  {result.check}")
        for finding in result.findings:
            rows = naming(finding, found)
            recorded = any(row.accepted() or not over for row in rows)
            blocking += not recorded
            mark = "     " if recorded else "BLOCK"
            print(
                f"  {mark} {finding.key}: {finding.text}"
                f" [{describe(rows)}]"
            )
        for gap in result.gaps:
            print(f"note  {result.check} not checked: {gap}")
        for limit in result.limits:
            print(f"note  {result.check} limit: {limit}")
    return blocking


def main(argv: Sequence[str] | None = None) -> int:
    """Run the guardrails and give the verdict.

    Args:
        argv: The arguments after the program name.

    Returns:
        The exit code.
    """
    arguments = parse_arguments(sys.argv[1:] if argv is None else argv)
    logging.basicConfig(format="%(message)s")
    try:
        results = run_checks(arguments)
        repository = arguments.repo.resolve()
        found = departures(repository)
        over = startup_over(log_rows(repository))
    except (OSError, RuntimeError, ValueError, KeyError):
        logger.exception("FAIL  the records cannot be read")
        return EXIT_UNREADABLE
    blocking = report(results, found, over=over)
    if arguments.mode == RELEASE:
        done = all(result.status() == "PASS" for result in results)
        print(f"process: {'COMPLETE' if done else 'NOT DONE'}")
        return EXIT_OK if done else EXIT_FAILED
    if blocking:
        print(f"FAIL  process: {blocking} findings block")
        return EXIT_FAILED
    print("note  process: no finding blocks; this is not a pass of PRC-1 to 9")
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
