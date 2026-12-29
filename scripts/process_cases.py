# python-kind: library
"""One planted breach for each lifecycle guardrail (GRD-10)."""

__all__ = [
    "CALCULATOR",
    "CASES",
    "DEVIATIONS",
    "LOG",
    "LONG_RUST",
    "MODEL",
    "SECOND",
    "append",
    "move",
    "place",
    "short",
]

from collections.abc import Callable
import json
import pathlib

from process_base import history
from process_base import run_git
from process_fixtures import build
from process_fixtures import commit_all
from process_fixtures import log_text
from process_fixtures import STARTED
from process_fixtures import Step

ENCODING = "utf-8"
LOG = "docs/TICKET-LOG.md"
DEVIATIONS = "DEVIATIONS.md"
CALCULATOR = "AS-12"
SECOND = "AS-06"
MODEL = "AS-40a"
LONG_RUST = "// planted\n" * 401 + "#[cfg(test)]\n"


def place(steps: list[Step], ticket: str) -> int:
    """Find a ticket in the planted history.

    Args:
        steps: The history.
        ticket: Its ID.

    Returns:
        Its place.
    """
    return [step.ticket for step in steps].index(ticket)


def move(steps: list[Step], ticket: str, before: str) -> None:
    """Do one ticket earlier than planned.

    Args:
        steps: The history.
        ticket: The one to move.
        before: The one it goes in front of.
    """
    step = steps.pop(place(steps, ticket))
    steps.insert(place(steps, before), step)


def short(folder: pathlib.Path, ticket: str) -> str:
    """Give the last commit of a ticket.

    Args:
        folder: The repository.
        ticket: The ticket.

    Returns:
        The abbreviated ID.
    """
    found = [one for one in history(folder) if one.ticket() == ticket]
    return found[-1].short()


def append(folder: pathlib.Path, path: str, text: str) -> None:
    """Add text to a file.

    Args:
        folder: The repository.
        path: The file.
        text: What to add.
    """
    with (folder / path).open("a", encoding=ENCODING) as stream:
        stream.write(text)


def early_code(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-1: a calculator before the delivery plan.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    move(steps, CALCULATOR, "AS-08a")
    build(folder, steps)
    return f"PRC-1 {short(folder, 'AS-12')}"


def early_feature(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-2: feature work before the last trial.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    move(steps, CALCULATOR, "AS-11b")
    build(folder, steps)
    return f"PRC-2 {CALCULATOR}"


def early_start(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-3: a ticket before its dependency.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    move(steps, SECOND, "AS-05")
    build(folder, steps)
    return "PRC-3 AS-06 AS-05"


def skipped_state(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-4: a ticket that was never in Checking.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The start of the finding expected.
    """
    steps[0].states.remove("Checking")
    build(folder, steps)
    return "PRC-4 AS-05@"


def failed_verdict(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-5: the verification agent did not pass.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    build(folder, steps)
    commit = history(folder)[0]
    record = {"scripts": "pass", "validation": "pass", "verification": "no"}
    target = folder / "records" / "verdicts" / f"{commit.full}.json"
    target.write_text(json.dumps(record), encoding=ENCODING)
    return f"PRC-5 {commit.short()}"


def no_requirements(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-6: a message with no requirement ID.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    step = steps[place(steps, SECOND)]
    step.message = step.message.replace("Requirements: PRC-1\n", "")
    build(folder, steps)
    return f"PRC-6 {short(folder, 'AS-06')}"


def too_long(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-6: more Rust than REV-1 allows.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    step = steps[place(steps, CALCULATOR)]
    step.files = {path: LONG_RUST for path in step.files}
    build(folder, steps)
    return f"PRC-6 {short(folder, 'AS-12')}"


def second_commit(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-6: two commits for one ticket.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    build(folder, steps)
    append(folder, "TRACE.md", "again\n")
    commit_all(folder, steps[0].message)
    return f"PRC-6 {short(folder, 'AS-05')}"


def late_calculator(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-7: a calculator written after the model.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    move(steps, MODEL, CALCULATOR)
    build(folder, steps)
    return f"PRC-7 {short(folder, 'AS-40a')}"


def lost_commit(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-8: a cited commit that exists but is not in the history.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    build(folder, steps)
    identity = ("-c", "user.name=planted", "-c", "user.email=p@invalid")
    command = ("commit-tree", "HEAD^{tree}", "-m", "lost")
    cited = run_git(folder, *identity, *command)[1].strip()[:7]
    row = log_text(steps).splitlines()[-1]
    append(folder, LOG, f"{row[:-2]}Note only, no state change {cited} |\n")
    append(folder, LOG, f"| AS-47 | Done | Done | 9 | x | Commit {cited} |\n")
    return f"PRC-8 {cited}"


def forced_push(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-8: the server saw a force push.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    build(folder, steps)
    events = [{"activity_type": "force_push", "after": "abcdef0123"}]
    target = folder / "records" / "activity.json"
    target.write_text(json.dumps(events), encoding=ENCODING)
    return "PRC-8 abcdef0"


def undecided(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-9: a departure still waiting for Jon after start-up.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    build(folder, steps)
    append(folder, DEVIATIONS, "| DEV-1 | x | y | why | Pending |\n")
    append(folder, LOG, STARTED)
    return "PRC-9 DEV-1"


CASES: tuple[Callable[[pathlib.Path, list[Step]], str], ...] = (
    early_code,
    early_feature,
    early_start,
    skipped_state,
    failed_verdict,
    no_requirements,
    too_long,
    second_commit,
    late_calculator,
    lost_commit,
    forced_push,
    undecided,
)
