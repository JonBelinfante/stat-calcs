# python-kind: library
"""Planted cases for the judge and the verdict record (GRD-10)."""

__all__ = [
    "BLOCKED",
    "CASES",
    "ENCODING",
    "expect",
    "FINDING",
    "gate",
    "PASSED",
    "records",
]

from collections.abc import Callable
import itertools
import json
import pathlib

from verdict_fixtures import behaviour
from verdict_fixtures import make
from verdict_fixtures import MESSAGE
from verdict_fixtures import Scratch

ENCODING = "utf-8"
PASSED = 0
PASSING = "pass"
VERDICT = "verdict"
OPEN_ID = "validation-1-1"
STAGED = "record staged"
CHANGE = "docs/change.md"
PLANTED = "planted"
BLOCKED = 1
REFUSED = 2
KEPT = {"HOME", "PATH", "USER", "LOGNAME", "TMPDIR", "SHELL", "LANG"}
# Set by macOS and Python themselves in any child.
ADDED = {"__CF_USER_TEXT_ENCODING", "LC_CTYPE"}
ISOLATION = ("--safe-mode", "--restricted", "--no-session-persistence")
LIMITS = {"--tools": "Read,Grep,Glob", "--permission-mode": "dontAsk"}  # AGT-4
FINDING = {
    "requirement": "QUA-1",
    "file": CHANGE,
    "line": 1,
    "failure": "the planted rule is broken by this line",
}
ANSWERED = "answer"
EARLIER = "earlier"
ANSWER = {VERDICT: PASSING, "findings": [], "observations": [], EARLIER: []}
FAILING = ANSWER | {VERDICT: "fail", "findings": [FINDING]}
NO_VERDICTS = (
    ("a failing exit", {"exit": 1}),
    ("an error marked success", {"is_error": True}),
    ("no answer", {ANSWERED: None}),
    ("an answer off the schema", {ANSWERED: ANSWER | {"more": 1}}),
    ("output that is not JSON", {"raw": PLANTED}),
    ("a run over time", {"sleep": 30}),
)
FAILS = (
    ("a fail verdict", {ANSWERED: FAILING}),
    ("a finding under pass", {ANSWERED: FAILING | {VERDICT: PASSING}}),
    ("a fail with no finding", {ANSWERED: ANSWER | {VERDICT: "fail"}}),
    ("a finding and an error", {ANSWERED: FAILING, "is_error": True}),
)


def records(scratch: Scratch) -> list[pathlib.Path]:
    """List the saved records.

    Args:
        scratch: The repository.

    Returns:
        Their files.
    """
    return sorted((scratch.repo / "records" / "verdicts").glob("*.json"))


def expect(
    found: tuple[int, str], wanted: int, text: str, name: str
) -> list[str]:
    """Require an exit status and a text that explains it.

    Args:
        found: The status and output.
        wanted: The status.
        text: What the output must hold.
        name: The case.

    Returns:
        What went wrong.
    """
    status, output = found
    if status == wanted and text in output:
        return []
    return [f"{name}: wanted {wanted} with {text!r}, got {status}:\n{output}"]


def gate(scratch: Scratch, message: str = MESSAGE) -> list[tuple[int, str]]:
    """Run both checks the hooks run.

    Args:
        scratch: The repository.
        message: The message being committed.

    Returns:
        What pre-commit's check and commit-msg's gave.
    """
    checkout = scratch.checkout()
    path = scratch.work / "committing"
    path.write_text(message, encoding=ENCODING)
    return [
        scratch.script(
            checkout, "verdict_check.py", "commit", f"--repo={checkout}"
        ),
        scratch.script(
            checkout,
            "verdict_check.py",
            "message",
            f"--repo={scratch.repo}",
            str(path),
        ),
    ]


def confinement(work: pathlib.Path) -> list[str]:
    """An agent is isolated, may only read and gets few variables.

    Args:
        work: The case's folder, after a run of the stand-in.

    Returns:
        What went wrong.
    """
    seen = json.loads((work / "validation.seen").read_text(ENCODING))
    argv = seen["argv"]
    wrong = []
    if not set(seen["env"]) <= KEPT | ADDED:
        wrong.append(f"the agent saw {seen['env']}")
    if not all(flag in argv for flag in ISOLATION):
        wrong.append(f"the agent was not isolated: {argv}")
    given = [pair for pair in itertools.pairwise(argv) if pair[0] in LIMITS]
    if sorted(given) != sorted(LIMITS.items()):
        wrong.append(f"the agent may do more than read: {argv}")
    return wrong


def a_pass(work: pathlib.Path) -> list[str]:
    """A clean run is recorded, accepted and isolated.

    Args:
        work: The case's folder.

    Returns:
        What went wrong.
    """
    scratch = make(work)
    wrong = expect(gate(scratch)[0], BLOCKED, "there is no", "unjudged")
    wrong += expect(scratch.judge(), PASSED, STAGED, PASSING)
    for found in gate(scratch, MESSAGE + "\n\n"):
        wrong += expect(found, PASSED, "ok    verdict record", "accepted")
    wrong += confinement(work)
    prompt = (work / "verification.prompt").read_text(ENCODING)
    return wrong + [
        f"the prompt lacks {text!r}"
        for text in ("+first change", "Second planted rule")
        if text not in prompt
    ]


def no_verdicts(work: pathlib.Path) -> list[str]:
    """Each way of giving no verdict blocks and may be run again.

    Args:
        work: The case's folder.

    Returns:
        What went wrong.
    """
    scratch = make(work)
    wrong = []
    for name, plan in NO_VERDICTS:
        behaviour(scratch, verification=plan)
        wrong += expect(scratch.judge(), BLOCKED, "no-verdict", name)
        if records(scratch):
            wrong.append(f"{name} left a record")
    behaviour(scratch)
    wrong += expect(scratch.judge(), PASSED, STAGED, "run again")
    return wrong


def fails(work: pathlib.Path) -> list[str]:
    """A fail blocks, and the same content is not run again.

    Args:
        work: The case's folder.

    Returns:
        What went wrong.
    """
    wrong = []
    for number, (name, plan) in enumerate(FAILS):
        scratch = make(work / str(number))
        behaviour(scratch, validation=plan)
        wrong += expect(scratch.judge(), BLOCKED, "agents: fail", name)
        behaviour(scratch)
        wrong += expect(scratch.judge(), REFUSED, "failed a verdict", name)
        if records(scratch):
            wrong.append(f"{name} left a record")
    return wrong


def earlier_findings(work: pathlib.Path) -> list[str]:
    """An open finding stays until an agent marks it resolved.

    Args:
        work: The case's folder.

    Returns:
        What went wrong.
    """
    scratch = make(work)
    behaviour(scratch, validation={ANSWERED: FAILING})
    wrong = expect(scratch.judge(), BLOCKED, OPEN_ID, "found")
    mark = {"id": OPEN_ID, "why": PLANTED}
    steps = (
        ("unmarked", ANSWER, BLOCKED, "agents: no-verdict"),
        (
            "still open",
            ANSWER | {EARLIER: [mark | {"status": "open"}]},
            BLOCKED,
            "agents: fail",
        ),
        (
            "resolved",
            ANSWER | {EARLIER: [mark | {"status": "resolved"}]},
            PASSED,
            STAGED,
        ),
    )
    for number, (name, answer, status, text) in enumerate(steps):
        scratch.write(CHANGE, f"attempt {number}\n")
        behaviour(scratch, validation={ANSWERED: answer})
        wrong += expect(scratch.judge(), status, text, name)
    prompt = (work / "validation.prompt").read_text(ENCODING)
    if OPEN_ID not in prompt:
        wrong.append("the open finding was not passed on")
    kept = json.loads(records(scratch)[0].read_text(ENCODING))["attempts"]
    if len(kept) != len(steps) + 1:
        wrong.append(f"{len(kept)} attempts are kept")
    return wrong


def refusals(work: pathlib.Path) -> list[str]:
    """A badly formed message or an unknown requirement is not judged.

    Args:
        work: The case's folder.

    Returns:
        What went wrong.
    """
    scratch = make(work)
    wrong = expect(
        scratch.judge("AS-01: no parts\n"), REFUSED, "does not say", "form"
    )
    unknown = MESSAGE.replace("QUA-1 to QUA-2", "QUA-9")
    wrong += expect(scratch.judge(unknown), REFUSED, "not found", "unknown")
    return wrong


def staged_meanwhile(work: pathlib.Path) -> list[str]:
    """Content staged while the scripts ran is not judged as checked.

    Args:
        work: The case's folder.

    Returns:
        What went wrong.
    """
    scratch = make(work)
    checkout = scratch.checkout()
    scratch.write(CHANGE, "staged while the scripts ran\n")
    path = scratch.work / "message"
    path.write_text(MESSAGE, encoding=ENCODING)
    words = (f"--repo={scratch.repo}", f"--checkout={checkout}")
    found = scratch.script(checkout, "judge.py", *words, f"--message={path}")
    wrong = expect(found, REFUSED, "not what the scripts checked", "moved")
    if records(scratch):
        wrong.append("content the scripts did not see has a record")
    return wrong


CASES: tuple[Callable[[pathlib.Path], list[str]], ...] = (
    a_pass,
    no_verdicts,
    fails,
    earlier_findings,
    refusals,
    staged_meanwhile,
)
