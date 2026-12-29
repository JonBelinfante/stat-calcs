# python-kind: library
"""Name a commit by what it holds, so that its record fits inside it.

The digest covers the whole tree without the record folder, and every
parent. A commit being made and one already made are named alike.
"""

__all__ = [
    "FOLDER",
    "REQUIRED_RULES",
    "digest",
    "digest_of",
    "entries",
    "in_folder",
    "index_state",
    "lineage",
    "message_hash",
    "parents",
    "record_path",
    "rules_of",
]

import hashlib
import pathlib
import subprocess

from process_base import run_git
from process_base import TIMEOUT_SECONDS

FOLDER = "records/verdicts"
ENCODING = "utf-8"
# The files that every record must hold the checksum of.
REQUIRED_RULES = (
    "docs/REVIEW-CHECKLIST.md",
    "scripts/agents/answer.schema.json",
    "scripts/agents/validation.md",
    "scripts/agents/verification.md",
)


def git_output(repository: pathlib.Path, *arguments: str) -> str:
    """Run a Git command that must succeed.

    Args:
        repository: The repository.
        *arguments: The command and its arguments.

    Returns:
        Its standard output.

    Raises:
        RuntimeError: If Git fails.
    """
    status, text = run_git(repository, *arguments)
    if status != 0:
        message = f"git {arguments[0]} failed in {repository}"
        raise RuntimeError(message)
    return text


def sha256(text: str) -> str:
    """Give the checksum of a text.

    Args:
        text: The text.

    Returns:
        Its SHA-256, in hexadecimal.
    """
    return hashlib.sha256(text.encode(ENCODING, "replace")).hexdigest()


def entries(repository: pathlib.Path, tree: str) -> dict[str, str]:
    """List every file of a tree.

    Args:
        repository: The repository.
        tree: A tree or commit.

    Returns:
        The mode, type and object ID of each path.
    """
    command = ("ls-tree", "-r", "-z", "--full-tree", tree)
    listing = git_output(repository, *command)
    found = {}
    for line in filter(None, listing.split("\0")):
        what, path = line.split("\t", 1)
        found[path] = what
    return found


def in_folder(path: str) -> bool:
    """Tell whether a path is in the record folder.

    Args:
        path: The path.

    Returns:
        True if it is.
    """
    return path.startswith(f"{FOLDER}/")


def digest_of(files: dict[str, str], above: list[str]) -> str:
    """Give the digest of a tree's files and its parents.

    Args:
        files: Every file, from `entries`.
        above: The full IDs of the parents, in order.

    Returns:
        The digest.
    """
    kept = [
        f"{what}\t{path}"
        for path, what in files.items()
        if not in_folder(path)
    ]
    return sha256("\0".join(kept) + "\0parents " + " ".join(above))


def digest(repository: pathlib.Path, tree: str, above: list[str]) -> str:
    """Give the digest of a tree and its parents.

    Args:
        repository: The repository.
        tree: A tree or commit.
        above: The full IDs of the parents, in order.

    Returns:
        The digest.
    """
    return digest_of(entries(repository, tree), above)


def rules_of(files: dict[str, str], paths: set[str]) -> dict[str, str]:
    """Give the checksums of the agents' rules as a tree holds them.

    Args:
        files: Every file, from `entries`.
        paths: The rule files.

    Returns:
        Git's ID of the content of each one the tree holds.
    """
    held = [path for path in sorted(paths) if path in files]
    return {path: files[path].split()[-1] for path in held}


def lineage(repository: pathlib.Path) -> dict[str, list[str]]:
    """Give the parents of every commit reachable from HEAD.

    Args:
        repository: The repository.

    Returns:
        The parents of each, by full ID.
    """
    text = git_output(repository, "log", "--format=%H %P", "HEAD")
    words = [line.split() for line in text.splitlines()]
    return {line[0]: line[1:] for line in words}


def parents(repository: pathlib.Path, commit: str) -> list[str]:
    """Give the parents of a commit.

    Args:
        repository: The repository.
        commit: The commit.

    Returns:
        Their full IDs, in order.
    """
    command = ("rev-list", "--parents", "--max-count=1", commit)
    return git_output(repository, *command).split()[1:]


def index_state(repository: pathlib.Path) -> tuple[str, list[str]]:
    """Read what a commit made now would hold.

    Args:
        repository: The repository.

    Returns:
        The staged tree and the parents the commit would have.
    """
    tree = git_output(repository, "write-tree").strip()
    above = [git_output(repository, "rev-parse", "HEAD").strip()]
    command = ("rev-parse", "--path-format=absolute", "--git-path")
    merging = git_output(repository, *command, "MERGE_HEAD").strip()
    other = pathlib.Path(merging)
    if other.is_file():
        above += other.read_text(encoding=ENCODING).split()
    return tree, above


def message_hash(repository: pathlib.Path, message: str) -> str:
    """Give the checksum of a commit message as Git tidies it.

    Args:
        repository: The repository.
        message: The message.

    Returns:
        The checksum after `git stripspace`.
    """
    done = subprocess.run(
        ["git", "-C", str(repository), "stripspace"],
        input=message,
        capture_output=True,
        text=True,
        check=True,
        timeout=TIMEOUT_SECONDS,
    )
    return sha256(done.stdout)


def record_path(name: str) -> str:
    """Give the file of a record.

    Args:
        name: The digest.

    Returns:
        The path within the repository.
    """
    return f"{FOLDER}/{name}.json"
