# python-kind: library
"""Check a saved verdict record against the commit it is inside."""

__all__ = ["Expected", "read_record", "record_problems"]

from dataclasses import dataclass
import json

from verdict_digest import REQUIRED_RULES
from verdict_outcome import FAIL
from verdict_outcome import Findings
from verdict_outcome import PASS
from verdict_outcome import replay

VERSION = 1
DIGEST = "digest"
MESSAGE = "message_sha256"


@dataclass(frozen=True)
class Expected:
    """What the commit itself says a record must hold.

    Attributes:
        digest: The digest of its tree and parents.
        parents: Their IDs.
        message: The checksum of its message, or nothing when the
            message is not yet known.
        rules: The checksum of each rule file the record names, and of
            each it must name.
    """

    digest: str
    parents: list[str]
    message: str
    rules: dict[str, str]


def read_record(text: str) -> dict[str, object]:
    """Read a record.

    Args:
        text: The file's content.

    Returns:
        The record, or an empty one if it is not a JSON object.
    """
    try:
        value = json.loads(text)
    except ValueError:
        return {}
    return value if isinstance(value, dict) else {}


def field_problems(record: dict[str, object], expected: Expected) -> list[str]:
    """Hold the record's own fields to the commit.

    Args:
        record: The record.
        expected: What it must hold.

    Returns:
        What is wrong.
    """
    wanted = (
        ("version", VERSION),
        (DIGEST, expected.digest),
        ("parents", expected.parents),
        ("scripts", PASS),
    )
    problems = [
        f"its {key} does not match"
        for key, value in wanted
        if record.get(key) != value
    ]
    if expected.message and record.get(MESSAGE) != expected.message:
        problems.append("its message is not the commit's message")
    rules = record.get("rules")
    if rules != expected.rules or not set(REQUIRED_RULES) <= set(rules):
        problems.append("its checksums of the agents' rules do not match")
    return problems


def attempt_problems(record: dict[str, object]) -> list[str]:
    """Require the last attempt to pass, and no earlier fail on it.

    Args:
        record: The record.

    Returns:
        What is wrong.
    """
    attempts = record.get("attempts")
    if not isinstance(attempts, list) or not attempts:
        return ["it holds no attempt"]
    if not all(isinstance(one, dict) for one in attempts):
        return ["an attempt cannot be read"]
    outcomes, still = replay(attempts)
    return last_problems(record, attempts[-1], outcomes[-1], still) + [
        "a failed verdict was run again on the same content"
        for one, outcome in zip(attempts, outcomes, strict=True)
        if one.get(DIGEST) == record.get(DIGEST) and outcome == FAIL
    ]


def last_problems(
    record: dict[str, object],
    last: dict[str, object],
    outcome: str,
    still: Findings,
) -> list[str]:
    """Require the last attempt to have passed on this content.

    Args:
        record: The record.
        last: Its last attempt.
        outcome: What that attempt amounts to.
        still: The findings open after it.

    Returns:
        What is wrong.
    """
    problems = []
    if outcome != PASS:
        problems.append(f"its last attempt is {outcome}, not pass")
    if any(still.values()):
        problems.append("a finding is still open")
    if any(last.get(key) != record.get(key) for key in (DIGEST, MESSAGE)):
        problems.append("its last attempt judged something else")
    return problems


def record_problems(
    record: dict[str, object], expected: Expected
) -> list[str]:
    """Judge a record.

    Args:
        record: The record, empty if it could not be read.
        expected: What the commit says it must hold.

    Returns:
        What is wrong, or nothing.
    """
    if not record:
        return ["it is not a JSON object"]
    return field_problems(record, expected) + attempt_problems(record)
