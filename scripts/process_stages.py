# python-kind: library
"""PRC-1 and PRC-7: stages in order and an independent model."""

__all__ = ["check_model", "check_stages"]

import re

from process_base import Commit
from process_base import Result
from process_plan import Ticket

# Section 12: the stage, the ticket that writes it and its document.
STAGES = (
    (1, "AS-05", "PRODUCT.md"),
    (2, "AS-06", "DESIGN.md"),
    (2, "AS-07", "openapi.yaml"),
    (2, "AS-07", ".proto"),
    (3, "AS-07a", "MODEL-VALIDATION.md"),
    (3, "AS-08", "TEST-STRATEGY.md"),
    (4, "AS-08a", "DELIVERY.md"),
    (7, "AS-37a", ""),
    (8, "AS-47", "REPORT.md"),
)
FIRST_LATE_STAGE = 7
CALCULATOR_STAGE = 6
MODEL = "model/"
COMPARISON = "results/validation/"
CORE = "crates/stats-core/"
INPUTS = re.compile(r"^Model inputs: main, testdata/weather$", re.M)


def calculators(
    commits: list[Commit],
    planned: dict[str, Ticket],
) -> list[int]:
    """Find the commits that hold calculator code.

    Args:
        commits: The history.
        planned: The tickets.

    Returns:
        Their places in the history: feature work that changes Rust.
    """
    return [
        index
        for index, commit in enumerate(commits)
        if commit.rust()
        and commit.ticket() in planned
        and planned[commit.ticket()].kind == "feature"
    ]


def stage_places(
    commits: list[Commit], result: Result
) -> list[tuple[int, str, int]]:
    """Find where each stage was committed.

    Trial commits also write DESIGN.md, so only the commit of the
    stage's own ticket counts.

    Args:
        commits: The history.
        result: Where to put the breaches.

    Returns:
        The stage, ticket and place of each one committed.
    """
    places = []
    for stage, ticket, document in STAGES:
        for index, commit in enumerate(commits):
            if commit.ticket() != ticket:
                continue
            if document and not any(
                path.endswith(document) for path in commit.changes
            ):
                result.fail(commit.short(), f"{ticket} without {document}")
            places.append((stage, ticket, index))
            break
    return places


def check_order_of(
    commits: list[Commit],
    places: list[tuple[int, str, int]],
    result: Result,
) -> None:
    """Require the stages to have been committed in order.

    Args:
        commits: The history.
        places: The stage, ticket and place of each one committed.
        result: Where to put the breaches.
    """
    ordered = sorted(places)
    coded = any(stage == CALCULATOR_STAGE for stage, _, _ in ordered)
    for (_, before, earlier), (stage, after, later) in zip(
        ordered, ordered[1:], strict=False
    ):
        name = commits[later].short()
        if later < earlier:
            result.fail(name, f"{after} came before {before}")
        if stage >= FIRST_LATE_STAGE and not coded:
            result.fail(name, f"{after} with no calculator")


def check_first_calculator(
    commits: list[Commit],
    first: int,
    places: list[tuple[int, str, int]],
    result: Result,
) -> None:
    """Require the documents of stages 1 to 4 before any calculator.

    Args:
        commits: The history.
        first: The place of the first calculator.
        places: The stage, ticket and place of each one committed.
        result: Where to put the breaches.
    """
    missing = {
        ticket for stage, ticket, _ in STAGES if stage < CALCULATOR_STAGE
    }
    missing -= {ticket for _, ticket, place in places if place < first}
    if missing:
        result.fail(
            commits[first].short(),
            f"first calculator before {', '.join(sorted(missing))}",
        )


def check_stages(
    commits: list[Commit],
    planned: dict[str, Ticket],
) -> Result:
    """PRC-1: the stages of section 12 ran in order.

    Args:
        commits: The history, oldest first.
        planned: The tickets.

    Returns:
        The result.
    """
    result = Result("PRC-1")
    places = stage_places(commits, result)
    code = calculators(commits, planned)
    if code:
        check_first_calculator(commits, code[0], places, result)
        places.append((CALCULATOR_STAGE, "the first calculator", code[0]))
    else:
        result.gaps.append("no calculator has been committed yet")
    check_order_of(commits, places, result)
    return result


def first_change(commits: list[Commit], folder: str) -> int:
    """Find the first commit that changes a folder.

    Args:
        commits: The history.
        folder: The path prefix.

    Returns:
        Its place, or -1.
    """
    for index, commit in enumerate(commits):
        if any(path.startswith(folder) for path in commit.changes):
            return index
    return -1


def judge_model(
    commits: list[Commit],
    planned: dict[str, Ticket],
    model: int,
    result: Result,
) -> None:
    """Judge the commit that first holds the model.

    Args:
        commits: The history.
        planned: The tickets.
        model: The place of that commit.
        result: Where to put the breaches.
    """
    name = commits[model].short()
    core = [
        index
        for index in calculators(commits, planned)
        if any(path.startswith(CORE) for path in commits[index].changes)
    ]
    if not core or core[-1] >= model:
        result.fail(name, "the model is not after the last calculator")
    if not INPUTS.search(commits[model].message):
        result.fail(name, "does not record what the model was written from")


def check_model(
    commits: list[Commit],
    planned: dict[str, Ticket],
) -> Result:
    """PRC-7: the model was written after the calculators.

    Args:
        commits: The history, oldest first.
        planned: The tickets.

    Returns:
        The result.
    """
    result = Result("PRC-7")
    model = first_change(commits, MODEL)
    compared = first_change(commits, COMPARISON)
    if model < 0:
        result.gaps.append("there is no model yet (AS-40a)")
        if compared >= 0:
            result.fail(commits[compared].short(), "compared with no model")
        return result
    judge_model(commits, planned, model, result)
    if compared < 0:
        result.gaps.append("no comparison has been committed yet")
    elif compared <= model:
        result.fail(
            commits[model].short(),
            "the model was not committed before comparison",
        )
    result.limits.append(
        "what the model's author read is only what the message records"
    )
    return result
