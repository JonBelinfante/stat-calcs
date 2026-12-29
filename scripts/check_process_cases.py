#!/usr/bin/env python3
# python-kind: script
"""Show that each lifecycle guardrail fails on a planted breach.

A small repository with a clean history is built in a scratch folder,
then once more for each breach. The real repository is not touched. The
rules on what a recorded departure changes are shown as well.

Usage:
    check_process_cases.py

Exit codes:
    0  every breach was caught and the clean history had none.
    1  one was not.
"""

from collections.abc import Callable
from concurrent.futures import ThreadPoolExecutor
import logging
import pathlib
import subprocess
import sys
import tempfile

from process_cases import CASES
from process_cases import no_requirements
from process_clause_cases import CLAUSE_CASES
from process_fixtures import commit_all
from process_fixtures import baseline
from process_fixtures import build
from process_fixtures import STARTED
from process_verdict_cases import RECORD_CASES

EXIT_OK = 0
EXIT_WRONG = 1
TIMEOUT_SECONDS = 120
WORKERS = 8
CHECKER = pathlib.Path(__file__).resolve().parent / "check_process.py"
HOOK_MODE = "hook"
ROW = "| DEV-1 | x | `{key}` | why | {decision} |\n"
PENDING = "Pending"
ACCEPTED = '1 January 2027: Jon accepted it ("yes").'
# The key's ending, the decision, whether start-up is over, the mode
# and the exit status wanted.
RECORDED = (
    ("", PENDING, False, HOOK_MODE, EXIT_OK),
    ("0", PENDING, False, HOOK_MODE, EXIT_WRONG),
    ("", PENDING, True, HOOK_MODE, EXIT_WRONG),
    ("", ACCEPTED, True, HOOK_MODE, EXIT_OK),
    ("", ACCEPTED, True, "release", EXIT_WRONG),
)

CANDIDATE = "candidate"
ENCODING = "utf-8"
DOCS = "docs"
NEW_TEXT = "new\n"
TRACE = "TRACE.md"
# The case, whether TRACE.md changes, the newest message and the exit
# status wanted.
PENDING_CASES = (
    ("message", True, CANDIDATE, EXIT_OK),
    ("content", False, CANDIDATE, EXIT_WRONG),
    ("earlier", True, CANDIDATE, EXIT_WRONG),
)

logger = logging.getLogger(__name__)


def run_checker(
    folder: pathlib.Path, mode: str, *options: str
) -> tuple[int, str]:
    """Run the guardrails on a planted repository.

    Args:
        folder: The repository.
        mode: hook or release.
        *options: Any more options.

    Returns:
        The exit status and the output.
    """
    done = subprocess.run(
        [
            sys.executable,
            "-E",
            "-s",
            "-B",
            str(CHECKER),
            f"--mode={mode}",
            f"--repo={folder}",
            f"--activity={folder / 'records' / 'activity.json'}",
            *options,
        ],
        capture_output=True,
        text=True,
        check=False,
        timeout=TIMEOUT_SECONDS,
    )
    return done.returncode, done.stdout + done.stderr


def clean_case(work: pathlib.Path) -> list[str]:
    """Require no finding on the clean history.

    Args:
        work: A scratch folder.

    Returns:
        What went wrong.
    """
    build(work / "clean", baseline())
    status, output = run_checker(work / "clean", HOOK_MODE)
    if status != EXIT_OK or "PRC-" not in output or "FAIL" in output:
        return [f"the clean history was not clean:\n{output}"]
    print("ok    the clean history has no finding")
    return []


def breach_case(
    work: pathlib.Path, plant: Callable[..., str]
) -> tuple[str, str]:
    """Require one planted breach to be found and to block.

    Args:
        work: A scratch folder.
        plant: The breach.

    Returns:
        The line to show, and what went wrong or nothing.
    """
    folder = work / plant.__name__
    key = plant(folder, baseline())
    status, output = run_checker(folder, HOOK_MODE)
    if status != EXIT_WRONG or f"BLOCK {key}" not in output:
        return "", f"{key} was not caught:\n{output}"
    return f"ok    {key.split()[0]}: {plant.__name__}", ""


def breach_cases(work: pathlib.Path) -> list[str]:
    """Require each planted breach to be found and to block.

    Each has a repository of its own, so they run side by side.

    Args:
        work: A scratch folder.

    Returns:
        What went wrong.
    """
    plants = CASES + CLAUSE_CASES + RECORD_CASES
    with ThreadPoolExecutor(max_workers=WORKERS) as pool:
        found = list(pool.map(breach_case, [work] * len(plants), plants))
    for line, _ in found:
        if line:
            print(line)
    return [wrong for _, wrong in found if wrong]


def recorded_cases(
    work: pathlib.Path, plant: Callable[..., str]
) -> list[str]:
    """Hold the rules on recorded departures.

    Args:
        work: A scratch folder.
        plant: A breach whose finding a row can quote.

    Returns:
        What went wrong.
    """
    wrong = []
    for number, case in enumerate(RECORDED):
        ending, decision, over, mode, wanted = case
        folder = work / f"recorded-{number}"
        key = plant(folder, baseline())
        row = ROW.format(key=key + ending, decision=decision)
        (folder / "DEVIATIONS.md").write_text(row, encoding=ENCODING)
        if over:
            with (folder / DOCS / "TICKET-LOG.md").open(
                "a", encoding=ENCODING
            ) as stream:
                stream.write(STARTED)
        status, output = run_checker(folder, mode)
        if status != wanted:
            wrong.append(f"recorded case {case}:\n{output}")
        else:
            print(f"ok    recorded departure: {case}")
    return wrong


def pending_cases(work: pathlib.Path) -> list[str]:
    """Hold what --pending excuses, and what it does not.

    Only the newest message is not yet known. Its content and every
    earlier commit are still judged.

    Args:
        work: A scratch folder.

    Returns:
        What went wrong.
    """
    wrong = []
    for name, traced, message, wanted in PENDING_CASES:
        folder = work / name
        build(folder, baseline())
        (folder / DOCS / "new.md").write_text(NEW_TEXT, encoding=ENCODING)
        if traced:
            (folder / TRACE).write_text(NEW_TEXT, encoding=ENCODING)
        commit_all(folder, message)
        if name == "earlier":
            (folder / TRACE).write_text("last\n", encoding=ENCODING)
            commit_all(folder, CANDIDATE)
        status, output = run_checker(folder, HOOK_MODE, "--pending")
        if status != wanted:
            wrong.append(f"pending case {name}:\n{output}")
        else:
            print(f"ok    pending commit: {name}")
    return wrong


def main() -> int:
    """Run every case.

    Returns:
        The exit code.
    """
    logging.basicConfig(format="%(message)s")
    with tempfile.TemporaryDirectory() as name:
        work = pathlib.Path(name)
        wrong = clean_case(work) + breach_cases(work)
        wrong += recorded_cases(work, no_requirements)
        wrong += pending_cases(work)
    for line in wrong:
        print(f"FAIL  {line}")
    if wrong:
        return EXIT_WRONG
    print("PASS  process guardrails")
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
