# python-kind: library
"""Build a small repository with a clean history, to plant breaches."""

__all__ = [
    "STARTED",
    "Step",
    "baseline",
    "build",
    "commit_all",
    "log_text",
]

from dataclasses import dataclass
from dataclasses import field
import json
import pathlib

from process_base import history
from process_base import run_git

NOTHING = "nothing"
MODEL_TICKET = "AS-40a"
CALCULATOR = "AS-12"
LINE = "\n"
ENCODING = "utf-8"
IN_PROGRESS = "In progress"
CHECKING = "Checking"
DONE = "Done"
SPEC = "SPEC.md"
HOUR = 60
RUST = "crates/stats-core/src/planted.rs"
TESTED = "pub fn planted() {}\n#[cfg(test)]\nmod tests {}\n"
MODEL_LINE = "Model inputs: main, testdata/weather\n"
# Ticket, section 16 increment, dependencies and the files it writes.
PLAN = (
    ("AS-05", 0, NOTHING, ("PRODUCT.md",)),
    ("AS-06", 0, "AS-05", ("DESIGN.md",)),
    ("AS-07", 0, "AS-06", ("openapi.yaml", "api.proto")),
    ("AS-07a", 0, "AS-07", ("MODEL-VALIDATION.md",)),
    ("AS-08", 0, "AS-07a", ("TEST-STRATEGY.md",)),
    ("AS-08a", 0, "AS-08", ("DELIVERY.md",)),
    ("AS-09", 0, NOTHING, ("trial-9.md",)),
    ("AS-10", 0, "AS-09", ("trial-10.md",)),
    ("AS-11", 0, NOTHING, ("trial-11.md",)),
    ("AS-11b", 0, NOTHING, ("trial-11b.md",)),
    (CALCULATOR, 1, "AS-08a, AS-10", (RUST,)),
    ("AS-37a", 1, CALCULATOR, ("runbook.md",)),
    (MODEL_TICKET, 1, CALCULATOR, ("model/model.py",)),
    ("AS-45", 1, MODEL_TICKET, ("results/validation/one.csv",)),
    ("AS-47", 1, "AS-45", ("REPORT.md",)),
)
# Log rows that end the start-up rule of BLD-6.
STARTED = "".join(
    f"| AS-04a | {before} | {after} | 2027-01-02T00:0{number}:00.000Z"
    " | x | |\n"
    for number, (before, after) in enumerate(
        (("To do", IN_PROGRESS), (IN_PROGRESS, CHECKING), (CHECKING, DONE))
    )
)
IDENTITY = (
    "user.name=planted",
    "user.email=planted@example.invalid",
    "commit.gpgsign=false",
    "core.hooksPath=/dev/null",
)


@dataclass
class Step:
    """One ticket of the planted history.

    Attributes:
        ticket: Its ID.
        files: Each file it writes, with the text.
        message: The commit message.
        states: The states the log takes it through.
        trace: Whether the commit updates TRACE.md.
    """

    ticket: str
    files: dict[str, str]
    message: str = ""
    states: list[str] = field(
        default_factory=lambda: [IN_PROGRESS, CHECKING, DONE]
    )
    trace: bool = True


def baseline() -> list[Step]:
    """Give a history that no check objects to.

    Returns:
        One step for each ticket, in order.
    """
    steps = []
    for ticket, _, _, paths in PLAN:
        files = {path: f"{ticket}\n" for path in paths}
        if RUST in files:
            files[RUST] = TESTED
        message = (
            f"{ticket}: planted\n\nWhy: to test.\n"
            "Requirements: PRC-1\nVerification: none.\n"
        )
        extra = MODEL_LINE if ticket == MODEL_TICKET else ""
        steps.append(Step(ticket, files, message + extra))
    return steps


def spec_text() -> str:
    """Give a delivery breakdown in the form of section 16.

    Returns:
        The text.
    """
    # Planned but never committed, so that STARTED names a ticket.
    lines = ["**AS-04a Planted**", "- Depends on: nothing"]
    for ticket, increment, depends, _ in PLAN:
        lines += [
            f"### 16.{increment + 1} Increment {increment}",
            f"**{ticket} Planted**",
            f"- Depends on: {depends}",
        ]
    return LINE.join(lines) + "\n"


def log_text(steps: list[Step]) -> str:
    """Give the ticket log that the steps would leave.

    Args:
        steps: The history.

    Returns:
        The Markdown table rows.
    """
    rows = []
    minute = 0
    for step in steps:
        before = "To do"
        for after in step.states:
            minute += 1
            time = f"2027-01-01T{minute // HOUR:02}:{minute % HOUR:02}:00.000Z"
            reason = "GO: planted" if step.ticket == "AS-10" else "planted"
            rows.append(
                f"| {step.ticket} | {before} | {after} | {time} |"
                f" {reason} | |"
            )
            before = after
    return LINE.join(rows) + LINE


def write(folder: pathlib.Path, path: str, text: str) -> None:
    """Write one file, making its folders.

    Args:
        folder: The repository.
        path: The file within it.
        text: Its content.
    """
    target = folder / path
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding=ENCODING)


def commit_all(folder: pathlib.Path, message: str) -> None:
    """Commit everything with a planted identity and no hooks.

    Args:
        folder: The repository.
        message: The commit message.

    Raises:
        RuntimeError: If Git fails.
    """
    settings = []
    for setting in IDENTITY:
        settings += ["-c", setting]
    for arguments in (
        ["add", "--all"],
        ["commit", "--quiet", "--allow-empty", "--message", message],
    ):
        if run_git(folder, *settings, *arguments)[0] != 0:
            failed = f"git {arguments[0]} failed in {folder}"
            raise RuntimeError(failed)


def build(folder: pathlib.Path, steps: list[Step]) -> None:
    """Make the repository, its records and a verdict for each commit.

    Args:
        folder: Where to make it, not yet existing.
        steps: The history.
    """
    folder.mkdir(parents=True)
    run_git(folder, "init", "--quiet", "--initial-branch=build")
    write(folder, SPEC, spec_text())
    write(folder, "DEVIATIONS.md", "# Deviations\n")
    write(
        folder,
        "config/tickets.json",
        json.dumps({"added": {}, "split": {}}),
    )
    write(folder, ".gitignore", "records/\n")
    for number, step in enumerate(steps, start=1):
        for path, text in step.files.items():
            write(folder, path, text)
        if step.trace:
            write(folder, "TRACE.md", f"{number}\n")
        write(folder, "docs/TICKET-LOG.md", log_text(steps[:number]))
        commit_all(folder, step.message)
    passed = dict.fromkeys(("scripts", "validation", "verification"), "pass")
    for commit in history(folder):
        name = f"records/verdicts/{commit.full}.json"
        write(folder, name, json.dumps(passed))
    write(folder, "records/activity.json", "[]")
