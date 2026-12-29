# python-kind: library
"""The planted breaches of PRC-5: results and verdicts (GRD-10)."""

__all__ = ["RECORD_CASES"]

from collections.abc import Callable
import json
import pathlib
import shutil

from process_base import history
from process_cases import append
from process_cases import LOG
from process_fixtures import build
from process_fixtures import passing_record
from process_fixtures import STARTED
from process_fixtures import Step

ENCODING = "utf-8"


def rewrite_record(
    folder: pathlib.Path, change: Callable[[dict[str, object]], None]
) -> str:
    """Change the saved record of the first commit.

    Args:
        folder: The repository.
        change: What to do to the record.

    Returns:
        The finding expected.
    """
    commit = history(folder)[0]
    target = folder / passing_record(folder, commit.full)
    record = json.loads(target.read_text(encoding=ENCODING))
    change(record)
    target.write_text(json.dumps(record), encoding=ENCODING)
    return f"PRC-5 {commit.short()}"


def refuse(record: dict[str, object]) -> None:
    """Turn the verification agent's verdict to fail.

    Args:
        record: The record.
    """
    runs = record["attempts"][-1]["agents"]
    run = dict(runs["verification"])
    run["answer"] = dict(run["answer"], verdict="fail")
    runs["verification"] = run


def failed_verdict(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-5: the verification agent did not pass.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    build(folder, steps)
    return rewrite_record(folder, refuse)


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


def unscripted(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-5: a record without passing script results.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    build(folder, steps)
    return rewrite_record(folder, lambda record: record.pop("scripts"))


def _reword(record: dict[str, object]) -> None:
    """Change the message judged, in the record and its last attempt.

    Both then agree, so only the commit's own message can show that
    neither judged it.

    Args:
        record: The record.
    """
    for part in (record, record["attempts"][-1]):
        part.update(message_sha256="0")


def other_message(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-5: a record that judged another message.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    build(folder, steps)
    return rewrite_record(folder, _reword)


def missing_record(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-5: one commit without a record once start-up is over.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    build(folder, steps)
    commit = history(folder)[0]
    (folder / passing_record(folder, commit.full)).unlink()
    append(folder, LOG, STARTED)
    return f"PRC-5 {commit.short()}"


def stray_record(folder: pathlib.Path, steps: list[Step]) -> str:
    """PRC-5: a file in the record folder for no commit.

    Args:
        folder: Where to build.
        steps: The planned history.

    Returns:
        The finding expected.
    """
    build(folder, steps)
    append(folder, "records/verdicts/stray.json", "{}")
    return "PRC-5 stray.json"


RECORD_CASES: tuple[Callable[[pathlib.Path, list[Step]], str], ...] = (
    failed_verdict,
    no_verdicts,
    unscripted,
    other_message,
    missing_record,
    stray_record,
)
