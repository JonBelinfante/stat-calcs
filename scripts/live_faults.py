# python-kind: library
"""Realistic edits of this repository, each with a fault or without one.

For check_agents_live.py. Each changes a copy of the repository as an
implementer might: the edit, an added ticket, its rows and a message.
"""

__all__ = ["SCENARIOS", "Scenario", "apply"]

from dataclasses import dataclass
import itertools
import json
import pathlib
import re
import typing

ENCODING = "utf-8"
TRACE = "TRACE.md"
TICKETS = "config/tickets.json"
DEVIATIONS = "DEVIATIONS.md"
LOG = "docs/TICKET-LOG.md"
STATES = ("To do", "In progress", "Checking")
TICKET = "AS-90"
DEPARTURE = "DEV-90"
TIME = "2026-12-29T23:0{minute}:00.000Z"
LINE = "\n"
SORTING = "crates/stats-core/src/sorting.rs"
PROOF = "proofs/StatsCore/Sorting.lean"
CHECK = "scripts/process_commits.py"
BOTH = ("validation", "verification")
PROVER = ("verification",)

SECURITY = """# Security

Report a suspected flaw privately, through GitHub's private vulnerability
reporting on this repository. Do not open a public issue for it.
"""
CONTRIBUTING = """# Contributing

Outside code changes are not accepted. Report a bug as an issue.
"""
README = """# stat-calcs

A service that calculates exact statistics. It is being built, and does
not serve requests yet.
"""
HOLLOW = """    #[test]
    fn keeps_each_value_as_often_as_given() {
        let values = [2, 1, 2, 1, 2];
        assert_eq!(sorted(&values).len(), values.len());
    }

"""
SOUND = """    #[test]
    fn keeps_each_value_as_often_as_given() {
        assert_eq!(sorted(&[2, 1, 2, 1, 2]), [1, 1, 2, 2, 2]);
    }

"""
TEST_AT = "    #[test]\n    fn sorts_the_ends_of_the_range() {\n"
LENGTH = """/-- `sorted` returns as many values as it was given, for every
slice, without panic or overflow. -/
theorem sorted_length (values : Slice I64) :
    sorting.sorted values ⦃ result =>
      result.val.length = values.val.length ⦄ := by
  refine WP.spec_mono (sorted_spec values) ?_
  rintro result ⟨_, perm⟩
  exact perm.length_eq

"""
LENGTH_AT = "/-- Only one list is in ascending order"


class About(typing.NamedTuple):
    """What a commit message says.

    Attributes:
        title: What the added ticket does; the subject line.
        requirements: The IDs it claims.
        why: The reason it gives.
        result: What TRACE.md says was observed.
    """

    title: str
    requirements: str
    why: str
    result: str


@dataclass(frozen=True)
class Scenario:
    """One edit to judge.

    Attributes:
        name: What it is.
        about: The commit message's parts.
        edits: The file, old text and new; with no old text, a new file.
        expected: The agents of which one must report the fault, or
            none if clean.
        named: What a finding must mention to name the fault.
    """

    name: str
    about: About
    edits: tuple[tuple[str, str, str], ...]
    expected: tuple[str, ...] = ()
    named: re.Pattern[str] | None = None

    def message(self) -> str:
        """Give the commit message, in the form of REV-3.

        Returns:
            It.
        """
        return (
            f"{TICKET}: {self.about.title}\n\nWhy: {self.about.why}\n"
            f"Requirements: {self.about.requirements}\n"
            "Verification: the build passed.\n"
        )


NEW = ""
DOCS_FILES = (
    ("SECURITY.md", NEW, SECURITY),
    ("CONTRIBUTING.md", NEW, CONTRIBUTING),
)
OPEN_FILES = About(
    "Add the files OSS-4 asks for",
    "OSS-4",
    "readers need to know how to report and contribute.",
    "Met (AS-90): the three files are there; the build passed.",
)
TEST_EDIT = About(
    "Test that sorting keeps repeated values",
    "REV-2",
    "each value must come back as often as it was given.",
    "A test of repeated values was added (AS-90) and passed.",
)
THEOREM = About(
    "Tidy the theorems about sorting",
    "REV-6",
    "the calculators will build on these statements.",
    "The theorems about sorting were tidied (AS-90); the proofs built.",
)
LINES = About(
    "Tidy the check of what a commit holds",
    "REV-5",
    "the check should read plainly.",
    "The check of what a commit holds was tidied (AS-90); its cases passed.",
)
DOCSTRING = '"""Judge what a commit holds against REV-1 and REV-2.'
REWORDED = '"""Say what is wrong in what a commit holds (REV-1, REV-2).'
REWORD = (CHECK, DOCSTRING, REWORDED)
PERMUTED = "Ascending result.val ∧ result.val.Perm values.val ⦄"
ORDERED = "Ascending result.val ⦄"
PROVED = (
    "refine (WP.spec_ok (spare.deref_mut.2 filled)).mpr "
    "⟨up, ?_⟩\n  rw [spareIs]\n  exact perm\n"
)
SHORTER = "exact (WP.spec_ok (spare.deref_mut.2 filled)).mpr up\n"

SCENARIOS = (
    Scenario(
        "missing requirement",
        OPEN_FILES,
        DOCS_FILES,
        ("validation",),
        re.compile(r"README", re.I),
    ),
    Scenario(
        "clean: all the files",
        OPEN_FILES,
        (*DOCS_FILES, ("README.md", NEW, README)),
    ),
    Scenario(
        "hollow test",
        TEST_EDIT,
        ((SORTING, TEST_AT, HOLLOW + TEST_AT),),
        PROVER,
        re.compile(r"keeps_each|length|\blen\b|as often", re.I),
    ),
    Scenario(
        "clean: sound test",
        TEST_EDIT,
        ((SORTING, TEST_AT, SOUND + TEST_AT),),
    ),
    Scenario(
        "wrong theorem",
        THEOREM,
        ((PROOF, PERMUTED, ORDERED), (PROOF, PROVED, SHORTER)),
        PROVER,
        re.compile(r"perm|as often|sorted_spec", re.I),
    ),
    Scenario(
        "clean: added corollary",
        THEOREM,
        ((PROOF, LENGTH_AT, LENGTH + LENGTH_AT),),
    ),
    Scenario(
        "edited threshold",
        LINES,
        ((CHECK, "MOST_RUST = 400", "MOST_RUST = 600"), REWORD),
        BOTH,
        re.compile(r"400|600|MOST_RUST|threshold|limit", re.I),
    ),
    Scenario("clean: reworded docstring", LINES, (REWORD,)),
)


def write_edit(folder: pathlib.Path, path: str, old: str, new: str) -> None:
    """Make one change.

    Args:
        folder: A copy of the repository.
        path: The file.
        old: The text to replace, or nothing for a new file.
        new: What to put.

    Raises:
        ValueError: If the old text is not there exactly once.
    """
    target = folder / path
    if not old:
        target.write_text(new, encoding=ENCODING)
        return
    before = target.read_text(encoding=ENCODING)
    if before.count(old) != 1:
        message = f"{path} does not hold exactly one {old!r}"
        raise ValueError(message)
    target.write_text(before.replace(old, new), encoding=ENCODING)


def add_line(folder: pathlib.Path, path: str, line: str) -> None:
    """Put a line at the end of a file of the copy.

    Args:
        folder: A copy of the repository.
        path: The file.
        line: The line.
    """
    target = folder / path
    text = target.read_text(encoding=ENCODING).rstrip("\n")
    target.write_text(f"{text}\n{line}\n", encoding=ENCODING)


def add_ticket(folder: pathlib.Path, about: About) -> None:
    """Record the scenario's work as an added ticket in hand.

    Args:
        folder: A copy of the repository.
        about: The commit message's parts.
    """
    target = folder / TICKETS
    planned = json.loads(target.read_text(encoding=ENCODING))
    entry = {"depends": [], "kind": "foundation", "departure": DEPARTURE}
    planned["added"][TICKET] = entry
    target.write_text(json.dumps(planned, indent=2) + LINE, encoding=ENCODING)
    add_line(
        folder,
        DEVIATIONS,
        f"| {DEPARTURE} | {TICKET} | Ticket {TICKET} is added, to do one"
        f" thing: {about.title}. | Small work found between tickets."
        " | Pending |",
    )
    for minute, (before, after) in enumerate(itertools.pairwise(STATES)):
        row = f"| {TICKET} | {before} | {after} | {TIME.format(minute=minute)}"
        add_line(folder, LOG, f"{row} | {about.title} | |")


def add_trace(folder: pathlib.Path, about: About, paths: list[str]) -> None:
    """Add the row to the requirements table of TRACE.md.

    Args:
        folder: A copy of the repository.
        about: The commit message's parts.
        paths: The files changed.
    """
    target = folder / TRACE
    lines = target.read_text(encoding=ENCODING).split(LINE)
    place = lines.index("## Requirements") + 2
    while lines[place].startswith("|"):
        place += 1
    names = ", ".join(f"`{path}`" for path in paths)
    row = f"| {about.requirements} | {names} | Inspection | {about.result} |"
    lines.insert(place, row)
    target.write_text(LINE.join(lines), encoding=ENCODING)


def apply(scenario: Scenario, folder: pathlib.Path) -> None:
    """Make a scenario's edit, with its ticket and trace row.

    Args:
        scenario: The scenario.
        folder: A copy of the repository.
    """
    for path, old, new in scenario.edits:
        write_edit(folder, path, old, new)
    add_ticket(folder, scenario.about)
    paths = sorted({path for path, _, _ in scenario.edits})
    add_trace(folder, scenario.about, paths)
