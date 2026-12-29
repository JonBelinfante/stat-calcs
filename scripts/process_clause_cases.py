# python-kind: library
"""More planted breaches: one for each further clause of a guardrail."""

__all__ = ["CLAUSE_CASES"]

from collections.abc import Callable
import pathlib
import shutil

from process_cases import append
from process_cases import CALCULATOR
from process_cases import DEVIATIONS
from process_cases import LOG
from process_cases import LONG_RUST
from process_cases import MODEL
from process_cases import move
from process_cases import place
from process_cases import SECOND
from process_cases import short
from process_fixtures import build
from process_fixtures import STARTED
from process_fixtures import Step


def no_ticket(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-6: a subject that names no planned ticket.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    step = steps[place(steps, SECOND)]
    step.message = step.message.replace(f"{SECOND}:", "AS-99:")
    build(folder, steps)
    return f"PRC-6 {short(folder, 'AS-99')}: names no planned ticket"


def no_trace(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-6: a commit that does not update TRACE.md.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    steps[place(steps, SECOND)].trace = False
    build(folder, steps)
    return f"PRC-6 {short(folder, SECOND)}: does not update TRACE.md"


def no_test(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-6: Rust with no test.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    step = steps[place(steps, CALCULATOR)]
    step.files = {path: "pub fn planted() {}\n" for path in step.files}
    build(folder, steps)
    commit = short(folder, CALCULATOR)
    return f"PRC-6 {commit}: changes Rust with no test or proof"


def long_fuzz(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-6: too much Rust outside the crates.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    steps[place(steps, SECOND)].files["fuzz/long.rs"] = LONG_RUST
    build(folder, steps)
    return f"PRC-6 {short(folder, SECOND)}: changes 402 lines of Rust"


def no_proto(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-1: stage 2 without its .proto file.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    del steps[place(steps, "AS-07")].files["api.proto"]
    build(folder, steps)
    return f"PRC-1 {short(folder, 'AS-07')}: AS-07 without .proto"


def no_inputs(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-7: a model that does not say what it was written from.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    step = steps[place(steps, MODEL)]
    step.message = step.message.replace("Model inputs:", "Inputs:")
    build(folder, steps)
    commit = short(folder, MODEL)
    return f"PRC-7 {commit}: does not record what the model was written"


def early_comparison(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-7: results compared before the model was committed.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    move(steps, "AS-45", MODEL)
    build(folder, steps)
    commit = short(folder, MODEL)
    return f"PRC-7 {commit}: the model was not committed before comparison"


def no_reason(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-9: a departure with no reason.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    build(folder, steps)
    append(folder, DEVIATIONS, "| DEV-1 | x | y |  | Pending |\n")
    append(folder, LOG, STARTED)
    return "PRC-9 DEV-1: no reason is given"


def no_verdicts(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-5: no saved verdicts once start-up is over.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    build(folder, steps)
    shutil.rmtree(folder / "records" / "verdicts")
    append(folder, LOG, STARTED)
    return "PRC-5 store"


CLAUSE_CASES: tuple[Callable[[pathlib.Path, list[Step]], str], ...] = (
    no_ticket,
    no_trace,
    no_test,
    long_fuzz,
    no_proto,
    no_inputs,
    early_comparison,
    no_reason,
    no_verdicts,
)
