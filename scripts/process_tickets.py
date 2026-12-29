# python-kind: library
"""PRC-2, PRC-3, PRC-4 and PRC-9: order and records of the tickets."""

__all__ = [
    "check_departures",
    "check_order",
    "check_risks",
    "check_workflow",
]

from process_base import Result
from process_plan import Ticket
from process_plan import TRIALS
from process_records import Departure
from process_records import done_times
from process_records import Row
from process_records import start_times

NO_ISSUES = (
    "GitHub Issues are not read (none until AS-08a); only the builder's "
    "docs/TICKET-LOG.md is"
)
NOTE = "Note only, no state change"
TO_DO = "To do"
IN_PROGRESS = "In progress"
CHECKING = "Checking"
BLOCKED = "Blocked"
DONE = "Done"
MOVES = frozenset(
    {
        (TO_DO, IN_PROGRESS),
        (IN_PROGRESS, CHECKING),
        (IN_PROGRESS, BLOCKED),
        (CHECKING, DONE),
        (CHECKING, IN_PROGRESS),
        (CHECKING, BLOCKED),
        (BLOCKED, IN_PROGRESS),
    }
)
IN_HAND = (IN_PROGRESS, CHECKING)


def check_risks(rows: list[Row], planned: dict[str, Ticket]) -> Result:
    """PRC-2: the trials were Done before feature work started.

    Args:
        rows: The ticket log.
        planned: The tickets.

    Returns:
        The result.
    """
    result = Result("PRC-2", gaps=[NO_ISSUES])
    done = done_times(rows)
    for name, start in start_times(rows).items():
        if name not in planned or planned[name].kind != "feature":
            continue
        late = [one for one in TRIALS if done.get(one, "9") > start]
        if late:
            result.fail(name, f"started before {', '.join(late)} was Done")
    check_verdict(rows, result)
    return result


def check_verdict(rows: list[Row], result: Result) -> None:
    """Require the go or no-go trial to have ended in GO.

    Args:
        rows: The ticket log.
        result: Where to put the breach.
    """
    verdicts = [
        row.reason
        for row in rows
        if row.ticket == "AS-10" and row.after == DONE
    ]
    if verdicts and not verdicts[0].startswith("GO"):
        result.fail("AS-10", "the go or no-go verdict is not GO")


def check_order(
    rows: list[Row],
    planned: dict[str, Ticket],
    numbers: set[str],
) -> Result:
    """PRC-3: no ticket started before its dependencies were Done.

    Args:
        rows: The ticket log.
        planned: The tickets.
        numbers: The DEV rows that exist.

    Returns:
        The result.
    """
    result = Result("PRC-3", gaps=[NO_ISSUES])
    done = done_times(rows)
    for name, start in start_times(rows).items():
        if name not in planned:
            result.fail(name, "is in neither the spec nor config/tickets.json")
            continue
        ticket = planned[name]
        if ticket.departure and ticket.departure not in numbers:
            result.fail(name, f"cites no such row as {ticket.departure}")
        for other in ticket.depends:
            if done.get(other, "9") > start:
                result.fail(f"{name} {other}", "started before it was Done")
    return result


def walk(rows: list[Row], result: Result) -> dict[str, str]:
    """Follow each ticket through its states.

    Args:
        rows: The ticket log.
        result: Where to put the breaches.

    Returns:
        The state each ticket ended in.
    """
    states = {}
    times = {}
    for row in rows:
        where = f"{row.ticket}@{row.time}"
        state = states.get(row.ticket, TO_DO)
        if row.before == row.after == state and NOTE in row.notes:
            continue
        if row.before != state or (row.before, row.after) not in MOVES:
            result.fail(where, f"{row.before} to {row.after} from {state}")
        if row.time <= times.get(row.ticket, ""):
            result.fail(where, "not later than the change before it")
        if not row.reason:
            result.fail(where, "no reason is given")
        states[row.ticket] = row.after
        times[row.ticket] = row.time
    return states


def check_workflow(
    rows: list[Row],
    committed: set[str],
    *,
    release: bool,
) -> Result:
    """PRC-4: each ticket went through its states, with reasons.

    Outside a release, the one ticket in hand need not be Done.

    Args:
        rows: The ticket log.
        committed: The tickets that have commits.
        release: Whether every ticket must be finished.

    Returns:
        The result.
    """
    result = Result("PRC-4", gaps=[NO_ISSUES])
    states = walk(rows, result)
    for name in sorted(committed - set(states)):
        result.fail(name, "has commits but is not in the log")
    open_now = [
        name
        for name in sorted(committed & set(states))
        if states[name] in IN_HAND
    ]
    if release or len(open_now) > 1:
        for name in open_now:
            result.fail(name, "has commits but is not Done")
    return result


def check_departures(found: list[Departure]) -> Result:
    """PRC-9: each departure has a reason and Jon's decision.

    Args:
        found: The rows of DEVIATIONS.md.

    Returns:
        The result.
    """
    result = Result("PRC-9")
    seen = set()
    for row in found:
        if row.number in seen:
            result.fail(row.number, "the number is used twice")
        seen.add(row.number)
        if not row.reason:
            result.fail(row.number, "no reason is given")
        if not row.decided():
            result.fail(row.number, "Jon has not decided it, or not closed")
    result.limits.append("a departure that nobody recorded cannot be found")
    return result
