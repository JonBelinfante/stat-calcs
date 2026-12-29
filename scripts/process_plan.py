# python-kind: library
"""The planned, added and split tickets, with their dependencies."""

__all__ = ["TRIALS", "Ticket", "tickets"]

from dataclasses import dataclass
import json
import pathlib
import re

ADDED = "config/tickets.json"
SPEC = "SPEC.md"
ENCODING = "utf-8"
DEPENDS = "depends"
TRIALS = ("AS-09", "AS-10", "AS-11", "AS-11b")
TICKET_ID = re.compile(r"AS-\d+[a-z]?\d*")
SPEC_TICKET = re.compile(
    r"""
    ^(?:\#\#\#\ 16\.(?P<increment>\d+)     # an increment's heading
    |\*\*(?P<ticket>AS-\d+[a-z]?)\          # a ticket's title
    |-\ Depends\ on:\ (?P<depends>.*))       # its dependencies
    """,
    re.VERBOSE,
)


@dataclass(frozen=True)
class Ticket:
    """One planned ticket.

    Attributes:
        depends: The tickets that must be Done first.
        kind: foundation, trial or feature.
        departure: The DEV row that added it, or nothing for the spec's.
    """

    depends: tuple[str, ...]
    kind: str
    departure: str = ""


def kind_of(ticket: str, increment: str) -> str:
    """Say what sort of work a ticket of the specification is.

    Args:
        ticket: The ticket ID.
        increment: The subsection of section 16 it is in.

    Returns:
        foundation, trial or feature.
    """
    if ticket in TRIALS:
        return "trial"
    return "foundation" if increment == "1" else "feature"


def dependencies(text: str) -> tuple[str, ...]:
    """Read one "Depends on" line of section 16.

    Args:
        text: What follows the colon.

    Returns:
        The tickets named.

    Raises:
        ValueError: If it is neither "nothing" nor a list of tickets.
    """
    if text.strip() == "nothing":
        return ()
    names = tuple(name.strip() for name in text.split(","))
    if not all(TICKET_ID.fullmatch(name) for name in names):
        message = f"dependencies cannot be read: {text!r}"
        raise ValueError(message)
    return names


def spec_tickets(text: str) -> dict[str, Ticket]:
    """Read the delivery breakdown of the specification.

    Args:
        text: SPEC.md.

    Returns:
        Each ticket with its dependencies.
    """
    found = {}
    increment = ""
    ticket = ""
    for line in text.splitlines():
        match = SPEC_TICKET.match(line)
        if match is None:
            continue
        increment = match["increment"] or increment
        ticket = match["ticket"] or ticket
        if match[DEPENDS] is not None and ticket:
            depends = dependencies(match[DEPENDS])
            found[ticket] = Ticket(depends, kind_of(ticket, increment))
    return found


def tickets(repository: pathlib.Path) -> dict[str, Ticket]:
    """Read the planned, added and split tickets.

    A split ticket is replaced by its parts, each after the one
    before, and whatever depended on it depends on every part.

    Args:
        repository: The repository.

    Returns:
        Each ticket with its dependencies.
    """
    spec = (repository / SPEC).read_text(encoding=ENCODING)
    found = spec_tickets(spec)
    extra = json.loads((repository / ADDED).read_text(encoding=ENCODING))
    for name, entry in extra["added"].items():
        depends = tuple(entry[DEPENDS])
        found[name] = Ticket(depends, entry["kind"], entry["departure"])
    for name, entry in extra["split"].items():
        whole = found.pop(name)
        before = whole.depends
        for part in entry["parts"]:
            found[part] = Ticket(before, whole.kind, entry["departure"])
            before = (*whole.depends, part)
        for other, ticket in tuple(found.items()):
            if name in ticket.depends:
                rest = [one for one in ticket.depends if one != name]
                depends = (*rest, *entry["parts"])
                found[other] = Ticket(depends, ticket.kind, ticket.departure)
    return found
