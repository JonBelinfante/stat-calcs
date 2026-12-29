# python-kind: library
"""Planted changes to a verdict record and its folder (GRD-10)."""

__all__ = ["TAMPER_CASES"]

from collections.abc import Callable
import json
import pathlib

from process_base import run_git
from process_fixtures import commit_all
from verdict_cases import BLOCKED
from verdict_cases import ENCODING
from verdict_cases import expect
from verdict_cases import FINDING
from verdict_cases import gate
from verdict_cases import PASSED
from verdict_cases import records
from verdict_fixtures import make
from verdict_fixtures import MESSAGE

ATTEMPTS = "attempts"
AGENT_RUNS = "agents"
FIRST = "validation"
ANSWER = "answer"
STAGED = "record staged"
HEAD = "HEAD"
QUIET = "--quiet"
END = "--"


def break_digest(record: dict[str, object]) -> None:
    """Change what was judged.

    Args:
        record: The record.
    """
    record["digest"] = "0"


def break_rules(record: dict[str, object]) -> None:
    """Change the checksum of a prompt.

    Args:
        record: The record.
    """
    record["rules"]["scripts/agents/validation.md"] = "0"


def drop_rules(record: dict[str, object]) -> None:
    """Leave out every checksum.

    Args:
        record: The record.
    """
    record["rules"] = {}


def drop_agent(record: dict[str, object]) -> None:
    """Leave out one agent.

    Args:
        record: The record.
    """
    del record[ATTEMPTS][-1][AGENT_RUNS]["verification"]


def add_finding(record: dict[str, object]) -> None:
    """Put a finding under a passing verdict.

    Args:
        record: The record.
    """
    runs = record[ATTEMPTS][-1][AGENT_RUNS]
    runs[FIRST][ANSWER]["findings"] = [FINDING]


def mark_error(record: dict[str, object]) -> None:
    """Say a run erred.

    Args:
        record: The record.
    """
    record[ATTEMPTS][-1][AGENT_RUNS][FIRST]["is_error"] = True


def drop_scripts(record: dict[str, object]) -> None:
    """Leave out the script results.

    Args:
        record: The record.
    """
    del record["scripts"]


def rerun_fail(record: dict[str, object]) -> None:
    """Put an earlier failed verdict on the same content.

    Args:
        record: The record.
    """
    failed = json.loads(json.dumps(record[ATTEMPTS][-1]))
    failed[AGENT_RUNS][FIRST][ANSWER]["verdict"] = "fail"
    record[ATTEMPTS].insert(0, failed)


def earlier_finding(record: dict[str, object]) -> None:
    """Put an earlier finding that no later attempt resolves.

    Args:
        record: The record.
    """
    rerun_fail(record)
    record[ATTEMPTS][0]["digest"] = "other"
    runs = record[ATTEMPTS][0][AGENT_RUNS]
    runs[FIRST][ANSWER]["findings"] = [FINDING]


TAMPERS = (
    break_digest,
    break_rules,
    drop_rules,
    drop_agent,
    add_finding,
    mark_error,
    drop_scripts,
    rerun_fail,
    earlier_finding,
)


def tampered(work: pathlib.Path) -> list[str]:
    """A changed record, message, content or folder is refused.

    Args:
        work: The case's folder.

    Returns:
        What went wrong.
    """
    scratch = make(work)
    wrong = expect(scratch.judge(), PASSED, STAGED, "tamper")
    path = records(scratch)[0]
    name = path.relative_to(scratch.repo).as_posix()
    good = path.read_text(ENCODING)
    for change in TAMPERS:
        record = json.loads(good)
        change(record)
        scratch.write(name, json.dumps(record))
        for found in gate(scratch):
            wrong += expect(found, BLOCKED, "FAIL", change.__name__)
    scratch.write(name, good)
    other = gate(scratch, MESSAGE.replace("to test", "to deceive"))[1]
    wrong += expect(other, BLOCKED, "not the commit's", "another message")
    stray = "records/verdicts/stray.json"
    scratch.write(stray, "{}")
    wrong += expect(gate(scratch)[0], BLOCKED, "record folder", "stray file")
    run_git(scratch.repo, "rm", QUIET, "--force", END, stray)
    scratch.write("docs/change.md", "changed after judging\n")
    wrong += expect(gate(scratch)[0], BLOCKED, "there is no", "new content")
    return wrong


def old_records(work: pathlib.Path) -> list[str]:
    """An earlier commit's record may not be changed or removed.

    Args:
        work: The case's folder.

    Returns:
        What went wrong.
    """
    scratch = make(work)
    wrong = expect(scratch.judge(), PASSED, STAGED, "first")
    name = records(scratch)[0].relative_to(scratch.repo).as_posix()
    commit_all(scratch.repo, MESSAGE)
    for what, text in (("changed", "{}"), ("removed", "")):
        scratch.write("docs/change.md", f"{what}\n")
        wrong += expect(scratch.judge(), PASSED, STAGED, what)
        if text:
            scratch.write(name, text)
        else:
            run_git(scratch.repo, "rm", QUIET, "--force", END, name)
        found = gate(scratch)[0]
        wrong += expect(found, BLOCKED, what, f"old record {what}")
        run_git(scratch.repo, "checkout", QUIET, HEAD, END, name)
    return wrong


TAMPER_CASES: tuple[Callable[[pathlib.Path], list[str]], ...] = (
    tampered,
    old_records,
)
