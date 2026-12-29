# python-kind: library
"""Read the ticket log, and the departures."""

__all__ = [
    "Departure",
    "Row",
    "departures",
    "done_times",
    "log_rows",
    "start_times",
    "startup_over",
]

from dataclasses import dataclass
import pathlib
import re

LOG = "docs/TICKET-LOG.md"
DEVIATIONS = "DEVIATIONS.md"
LOG_CELLS = 6
DEVIATION_CELLS = 5
ROW_TICKET = re.compile(r"^\| *AS-")
ROW_DEVIATION = re.compile(r"^\| *DEV-")
KEY = re.compile(r"`(PRC-\d [^`]+)`")
DECIDED = re.compile(r"^\d{1,2} [A-Z][a-z]+ \d{4}: ")
ACCEPTED = re.compile(
    r"""
    ^\d{1,2}\ [A-Z][a-z]+\ \d{4}:\   # the date of the decision
    Jon\ accepted\                    # and only these words
    """,
    re.VERBOSE,
)
STARTUP = "AS-04a"
STARTUP_PARTS = (
    "AS-04a1",
    "AS-04a2",
    "AS-04a3",
    "AS-04a4",
    "AS-04a5",
)
DONE = "Done"
IN_PROGRESS = "In progress"


@dataclass(frozen=True)
class Row:
    """One row of the ticket log.

    Attributes:
        ticket: The ticket ID.
        before: The state it left.
        after: The state it entered.
        time: The UTC time, which sorts as text.
        reason: Why.
        notes: Anything more.
    """

    ticket: str
    before: str
    after: str
    time: str
    reason: str
    notes: str


@dataclass(frozen=True)
class Departure:
    """One row of DEVIATIONS.md.

    Attributes:
        number: The DEV number.
        reason: Why it happened.
        decision: Jon's decision, or Pending.
        keys: The findings the row names.
    """

    number: str
    reason: str
    decision: str
    keys: frozenset[str]

    def decided(self) -> bool:
        """Tell whether a dated decision closes the row.

        Returns:
            False for Pending, or one that says it is not closed.
        """
        dated = DECIDED.match(self.decision) is not None
        return dated and "Not closed" not in self.decision

    def accepted(self) -> bool:
        """Tell whether Jon accepted the departure.

        Returns:
            True only for a closed row saying "Jon accepted".
        """
        return self.decided() and ACCEPTED.match(self.decision) is not None


def cells(line: str) -> list[str]:
    """Split a Markdown table row.

    Args:
        line: The row.

    Returns:
        Its cells, without the outer pipes.
    """
    return [cell.strip() for cell in line.strip()[1:-1].split("|")]


def table(
    path: pathlib.Path, start: re.Pattern[str], width: int
) -> list[list[str]]:
    """Read the rows of one table.

    Args:
        path: The Markdown file.
        start: What a wanted row begins with.
        width: How many cells it has.

    Returns:
        The cells of each row.

    Raises:
        ValueError: If a row has another number of cells.
    """
    lines = path.read_text(encoding="utf-8").splitlines()
    rows = [cells(line) for line in lines if start.match(line)]
    wrong = [row[0] for row in rows if len(row) != width]
    if wrong:
        message = f"{path.name}: rows with wrong cells: {wrong}"
        raise ValueError(message)
    return rows


def log_rows(repository: pathlib.Path) -> list[Row]:
    """Read the ticket log.

    Args:
        repository: The repository.

    Returns:
        The rows in file order.
    """
    found = table(repository / LOG, ROW_TICKET, LOG_CELLS)
    return [Row(*row) for row in found]


def departures(repository: pathlib.Path) -> list[Departure]:
    """Read the departures.

    Args:
        repository: The repository.

    Returns:
        The rows in file order.
    """
    found = table(repository / DEVIATIONS, ROW_DEVIATION, DEVIATION_CELLS)
    return [
        Departure(number, reason, decision, frozenset(KEY.findall(what)))
        for number, _, what, reason, decision in found
    ]


def done_times(rows: list[Row]) -> dict[str, str]:
    """Give when each ticket became Done.

    Args:
        rows: The log.

    Returns:
        The first time each entered Done.
    """
    found = {}
    for row in rows:
        if row.after == DONE and row.before != DONE:
            found.setdefault(row.ticket, row.time)
    return found


def start_times(rows: list[Row]) -> dict[str, str]:
    """Give when work on each ticket started.

    Args:
        rows: The log.

    Returns:
        The first time each entered In progress.
    """
    found = {}
    for row in rows:
        if row.after == IN_PROGRESS:
            found.setdefault(row.ticket, row.time)
    return found


def startup_over(rows: list[Row]) -> bool:
    """Tell whether the start-up rule of BLD-6 has ended.

    Args:
        rows: The log.

    Returns:
        True once every part of AS-04a is Done.
    """
    done = done_times(rows)
    return STARTUP in done or all(part in done for part in STARTUP_PARTS)
