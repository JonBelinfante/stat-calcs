# python-kind: library
"""Decide what each agent's answer amounts to: pass, fail or no verdict.

The judge and the record check share these rules, so no record is
accepted on its own say-so. An answer that reports a failure or a
finding is a fail, however the run ended. Only an answer from a clean
run, with every earlier open finding marked, can pass.
"""

__all__ = [
    "AGENTS",
    "FAIL",
    "Findings",
    "NO_VERDICT",
    "PASS",
    "assess",
    "open_after",
    "outcome_of",
    "replay",
]

from collections.abc import Callable

type Findings = dict[str, dict[str, object]]

AGENTS = ("validation", "verification")
PASS = "pass"
FAIL = "fail"
NO_VERDICT = "no-verdict"
ANSWER_KEYS = {"verdict", "findings", "observations", "earlier"}
FINDING_KEYS = {"requirement", "file", "line", "failure"}
EARLIER_KEYS = {"id", "status", "why"}
RESOLVED = "resolved"
STATUSES = (RESOLVED, "open")
VERDICT = "verdict"
ID = "id"
STATUS = "status"
EARLIER = "earlier"
FINDINGS = "findings"


def is_text(value: object) -> bool:
    """Tell whether a value is text with something in it.

    Args:
        value: The value.

    Returns:
        True if it is.
    """
    return isinstance(value, str) and bool(value.strip())


def is_finding(value: object) -> bool:
    """Tell whether a finding has everything it needs.

    Args:
        value: One entry of "findings".

    Returns:
        True if it names a requirement, file, line and failure.
    """
    if not isinstance(value, dict) or set(value) != FINDING_KEYS:
        return False
    line = value["line"]
    texts = ("requirement", "file", "failure")
    return type(line) is int and line >= 1 and all(
        is_text(value[key]) for key in texts
    )


def is_mark(value: object) -> bool:
    """Tell whether a mark on an earlier finding is complete.

    Args:
        value: One entry of "earlier".

    Returns:
        True if it names the finding and says whether it is resolved.
    """
    if not isinstance(value, dict) or set(value) != EARLIER_KEYS:
        return False
    return is_text(value[ID]) and value[STATUS] in STATUSES


def is_string(value: object) -> bool:
    """Tell whether a value is text.

    Args:
        value: One entry of "observations".

    Returns:
        True if it is.
    """
    return isinstance(value, str)


def is_list_of(value: object, test: Callable[[object], bool]) -> bool:
    """Tell whether a value is a list whose entries all pass a test.

    Args:
        value: The value.
        test: The test of one entry.

    Returns:
        True if it is.
    """
    return isinstance(value, list) and all(test(one) for one in value)


def is_answer(value: object) -> bool:
    """Tell whether an answer follows the schema.

    Args:
        value: The structured output of one run.

    Returns:
        True if it does.
    """
    if not isinstance(value, dict) or set(value) != ANSWER_KEYS:
        return False
    wanted = (
        (FINDINGS, is_finding),
        ("observations", is_string),
        (EARLIER, is_mark),
    )
    return value[VERDICT] in (PASS, FAIL) and all(
        is_list_of(value[key], test) for key, test in wanted
    )


def is_clean(run: dict[str, object]) -> bool:
    """Tell whether a run ended as it should.

    Args:
        run: What was saved of it.

    Returns:
        True for exit 0, in time and with no error.
    """
    ended = (run.get("exit"), run.get("timed_out"), run.get("is_error"))
    # Written out, so that 0 is not taken for False.
    return repr(ended) == "(0, False, False)"


def says_fail(answer: object) -> bool:
    """Tell whether an answer reports a problem, well formed or not.

    Args:
        answer: The structured output of one run.

    Returns:
        True for a fail verdict, a finding or a finding still open.
    """
    if not isinstance(answer, dict):
        return False
    marks = answer.get(EARLIER)
    still = isinstance(marks, list) and any(
        isinstance(one, dict) and one.get(STATUS) == "open" for one in marks
    )
    return answer.get(VERDICT) == FAIL or bool(answer.get(FINDINGS)) or still


def assess(run: object, open_ids: set[str]) -> str:
    """Judge one agent's run.

    Args:
        run: What was saved of it: exit, timed_out, is_error and answer.
        open_ids: The findings it had still open before this run.

    Returns:
        PASS, FAIL or NO_VERDICT.
    """
    if not isinstance(run, dict):
        return NO_VERDICT
    answer = run.get("answer")
    if says_fail(answer):
        return FAIL
    if not is_clean(run) or not is_answer(answer):
        return NO_VERDICT
    marked = {one[ID] for one in answer[EARLIER]}
    return PASS if open_ids <= marked else NO_VERDICT


def resolved_ids(marks: object) -> set[str]:
    """Give the findings an answer marks resolved.

    Args:
        marks: Its "earlier" list, well formed or not.

    Returns:
        Their IDs.
    """
    return {
        one.get(ID)
        for one in marks or []
        if isinstance(one, dict) and one.get(STATUS) == RESOLVED
    }


def open_after(
    run: object, before: dict[str, object], prefix: str
) -> dict[str, object]:
    """Give the findings an agent has open after a run.

    Args:
        run: What was saved of it.
        before: Those open before it, by ID.
        prefix: What the IDs of new findings start with.

    Returns:
        Those open now, by ID. A run without a verdict changes nothing.
    """
    if assess(run, set(before)) == NO_VERDICT:
        return before
    answer = run["answer"]
    closed = resolved_ids(answer.get(EARLIER))
    left = {key: value for key, value in before.items() if key not in closed}
    for number, finding in enumerate(answer.get(FINDINGS) or [], start=1):
        left[f"{prefix}-{number}"] = finding
    return left


def outcome_of(attempt: object, before: dict[str, dict[str, object]]) -> str:
    """Judge one attempt, both agents together.

    Args:
        attempt: What was saved of it.
        before: The findings open before it, for each agent.

    Returns:
        FAIL if either failed, else NO_VERDICT if either gave none.
    """
    runs = attempt.get("agents") if isinstance(attempt, dict) else None
    if not isinstance(runs, dict):
        return NO_VERDICT
    found = [assess(runs.get(name), set(before[name])) for name in AGENTS]
    if FAIL in found:
        return FAIL
    return NO_VERDICT if NO_VERDICT in found else PASS


def replay(attempts: list[object]) -> tuple[list[str], Findings]:
    """Go through the attempts at one commit, oldest first.

    Args:
        attempts: What was saved of each.

    Returns:
        The outcome of each, and the findings still open at the end.
    """
    still = {name: {} for name in AGENTS}
    outcomes = []
    for number, attempt in enumerate(attempts, start=1):
        outcomes.append(outcome_of(attempt, still))
        runs = attempt.get("agents") if isinstance(attempt, dict) else None
        for name in AGENTS:
            run = runs.get(name) if isinstance(runs, dict) else None
            prefix = f"{name}-{number}"
            still[name] = open_after(run, still[name], prefix)
    return outcomes, still
