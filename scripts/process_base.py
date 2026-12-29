# python-kind: library
"""Results, findings and the Git history the lifecycle checks read."""

__all__ = [
    "Commit",
    "Finding",
    "Result",
    "file_at",
    "history",
    "run_git",
]

from dataclasses import dataclass
from dataclasses import field
import pathlib
import re
import subprocess

TIMEOUT_SECONDS = 120
SHORT = 7
SUBJECT = re.compile(r"^(AS-\d+[a-z]?\d*): ")
FORMAT = "%x01%H%x00%B%x02"


@dataclass(frozen=True)
class Finding:
    """One breach, named by a key that a departure can quote.

    Attributes:
        key: The check and what it found, such as "PRC-6 618d293".
        text: What is wrong.
    """

    key: str
    text: str


@dataclass
class Result:
    """What one check found and what it could not look at.

    Attributes:
        check: The requirement ID.
        findings: The breaches.
        gaps: What could not be checked, so that it cannot pass.
        limits: What the method never shows.
    """

    check: str
    findings: list[Finding] = field(default_factory=list)
    gaps: list[str] = field(default_factory=list)
    limits: list[str] = field(default_factory=list)

    def fail(self, what: str, text: str) -> None:
        """Add a breach.

        Args:
            what: The commit, ticket or row concerned.
            text: What is wrong.
        """
        self.findings.append(Finding(f"{self.check} {what}", text))

    def status(self) -> str:
        """Give the one-word answer.

        Returns:
            FAIL, NOT CHECKABLE YET or PASS, the worst that applies.
        """
        if self.findings:
            return "FAIL"
        return "NOT CHECKABLE YET" if self.gaps else "PASS"


@dataclass(frozen=True)
class Commit:
    """One commit, compared with its first parent.

    Attributes:
        full: The commit ID.
        message: The whole message.
        changes: Each changed path with its added and removed lines.
    """

    full: str
    message: str
    changes: dict[str, int]

    def short(self) -> str:
        """Give the abbreviated ID.

        Returns:
            The first seven characters.
        """
        return self.full[:SHORT]

    def ticket(self) -> str:
        """Give the ticket the subject names.

        Returns:
            The ticket ID, or an empty string.
        """
        match = SUBJECT.match(self.message)
        return match.group(1) if match else ""

    def rust(self) -> list[str]:
        """Give the changed Rust files of the crates.

        Returns:
            Their paths.
        """
        return [
            path
            for path in self.changes
            if path.startswith("crates/") and path.endswith(".rs")
        ]


def run_git(repository: pathlib.Path, *arguments: str) -> tuple[int, str]:
    """Run one Git command in a repository.

    Args:
        repository: The repository.
        *arguments: The command and its arguments.

    Returns:
        The exit status and the standard output.
    """
    done = subprocess.run(
        ["git", "-C", str(repository), "-c", "core.quotePath=false"]
        + list(arguments),
        capture_output=True,
        text=True,
        check=False,
        timeout=TIMEOUT_SECONDS,
    )
    return done.returncode, done.stdout


def parse_commit(block: str) -> Commit:
    """Read one commit from the log output.

    Args:
        block: The ID, message and line counts.

    Returns:
        The commit.
    """
    head, counts = block.split("\x02", 1)
    full, message = head.split("\x00", 1)
    changes = {}
    for line in counts.strip().splitlines():
        added, removed, path = line.split("\t", 2)
        # Git gives "-" for a binary file, which has no lines.
        changes[path] = sum(
            int(number) for number in (added, removed) if number != "-"
        )
    return Commit(full, message, changes)


def history(repository: pathlib.Path) -> list[Commit]:
    """Read every commit reachable from HEAD, oldest first.

    Args:
        repository: The repository.

    Returns:
        The commits.

    Raises:
        RuntimeError: If Git cannot give the history.
    """
    status, text = run_git(
        repository,
        "log",
        "--reverse",
        "--topo-order",
        "--numstat",
        "--no-renames",
        "--diff-merges=first-parent",
        f"--format={FORMAT}",
        "HEAD",
    )
    if status != 0:
        message = f"git cannot read the history of {repository}"
        raise RuntimeError(message)
    return [parse_commit(block) for block in text.split("\x01")[1:]]


def file_at(repository: pathlib.Path, commit: str, path: str) -> str:
    """Give a file as one commit holds it.

    Args:
        repository: The repository.
        commit: The commit ID.
        path: The file.

    Returns:
        Its text, or an empty string if the commit does not hold it.
    """
    status, text = run_git(repository, "show", f"{commit}:{path}")
    return text if status == 0 else ""
