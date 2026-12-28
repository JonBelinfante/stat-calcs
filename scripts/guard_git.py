# python-kind: library
"""Decide whether one git command is one the builder must not run."""

__all__ = ["Session", "judge_git"]

from dataclasses import dataclass
import pathlib
import re
import subprocess

MAIN = "main"
OPTION_MARK = "-"
FOLDER_OPTION = "-C"
GIT_TIMEOUT_SECONDS = 20
MOVES_HOOKS = "it moves the hooks"
PROTECTED_SETTING = re.compile(
    r"""(core\.hookspath|core\.worktree   # where hooks are found
        |alias\.|user\.signingkey|include)  # renames, keys, other files
    """,
    re.IGNORECASE | re.VERBOSE,
)
# Short options of commit that may stand before -n in one cluster.
SKIP_IN_CLUSTER = re.compile(r"-[abdeiopqsuvz]*n")
FORCING_OPTIONS = (
    "--force",
    "--mirror",
    "--all",
    "--branches",
    "--delete",
    "--tags",
    "--follow-tags",
    "--prune",
)
VALUE_OPTIONS = frozenset(
    {FOLDER_OPTION, "--git-dir", "--work-tree", "--namespace"}
)
SETTING_FLAGS = frozenset({"-c", "--config-env"})
READING = frozenset({"--get", "--get-all", "--list", "-l", "get", "list"})
EDITING = frozenset(
    {"-e", "--edit", "edit", "--remove-section", "--rename-section"}
)
WRITING = frozenset(
    {"--unset", "--unset-all", "--add", "--replace-all", "set", "unset"}
)
TAG_READS = re.compile(r"-v|--verify|-l|--list|-n|--points-at")
TAG_WRITES = re.compile(
    r"""-[asudfmF]                      # short options that make or remove
        |--(sign|delete|force|annot|local)  # and the long ones
    """,
    re.VERBOSE,
)
FORCING_CLUSTER = re.compile(r"-[a-z]*[fd]")
BRANCH_FORCES = frozenset({"-f", "-M", "-C", "-D", "--force"})


@dataclass
class Session:
    """What is known while one request is judged.

    Attributes:
        folder: The folder the commands run in.
        switched_to_main: Whether an earlier command moved to main.
    """

    folder: pathlib.Path
    switched_to_main: bool = False


def judge_git(words: list[str], session: Session) -> str | None:
    """Judge the arguments of one git command.

    Args:
        words: The words after `git`.
        session: The state of the request.

    Returns:
        Why the command is blocked, or None when it is allowed.
    """
    reason, folder, rest = _read_options(words, session.folder)
    if reason or not rest:
        return reason
    if "--no-verify" in rest:
        return "it skips the hooks"
    _note_switch(rest, session)
    judge = JUDGES.get(rest[0])
    if judge is None:
        return None
    return judge(rest[1:], Session(folder, session.switched_to_main))


# Judge git's own options; give the folder and what follows them.
def _read_options(
    words: list[str], folder: pathlib.Path
) -> tuple[str | None, pathlib.Path, list[str]]:
    rest = list(words)
    while rest and rest[0].startswith(OPTION_MARK):
        option = rest.pop(0)
        value = rest[0] if rest else ""
        reason = _judge_option(option, value)
        if reason:
            return reason, folder, rest
        if option == FOLDER_OPTION:
            folder = folder / value
        if option in VALUE_OPTIONS | SETTING_FLAGS and rest:
            rest.pop(0)
    return None, folder, rest


# Refuse an option of git that changes what the hooks or names mean.
def _judge_option(option: str, value: str) -> str | None:
    if "hookspath" in option.lower():
        return MOVES_HOOKS
    if option in SETTING_FLAGS and PROTECTED_SETTING.match(value):
        return "it overrides the hooks or an alias"
    return None


# Remember a move to or from main for the commands that follow.
def _note_switch(rest: list[str], session: Session) -> None:
    if rest[0] in ("checkout", "switch") and "--" not in rest:
        session.switched_to_main = MAIN in rest[1:]


# Ask git a question; None when the answer is no.
def _git_says(folder: pathlib.Path, *arguments: str) -> str | None:
    done = subprocess.run(
        ["git", FOLDER_OPTION, str(folder), *arguments],
        capture_output=True,
        text=True,
        check=False,
        timeout=GIT_TIMEOUT_SECONDS,
    )
    return done.stdout.strip() if done.returncode == 0 else None


# Say whether the branch in use, or just switched to, is main.
def _is_on_main(session: Session) -> bool:
    if session.switched_to_main:
        return True
    branch = _git_says(session.folder, "symbolic-ref", "--short", "HEAD")
    return branch == MAIN


# Judge a command that adds to or rewrites the branch in use.
def _changes_branch(words: list[str], session: Session) -> str | None:
    del words
    return "it would change main" if _is_on_main(session) else None


# Judge git commit.
def _commit(words: list[str], session: Session) -> str | None:
    if _is_on_main(session):
        return "it commits on main"
    if any(SKIP_IN_CLUSTER.match(word) for word in words):
        return "it skips the hooks"
    return None


# Judge git push.
def _push(words: list[str], session: Session) -> str | None:
    forced = next(filter(_is_forcing, words), None)
    if forced:
        return f"git push {forced}"
    specs = _refspecs(words)
    if not specs:
        return "it pushes main" if _is_on_main(session) else None
    reasons = (_refspec(spec, session) for spec in specs)
    return next((reason for reason in reasons if reason), None)


# Give the words of a push that name what to send.
def _refspecs(words: list[str]) -> list[str]:
    return [word for word in words if not word.startswith(OPTION_MARK)][1:]


# Say whether an option forces, deletes or sends more than a branch.
def _is_forcing(word: str) -> bool:
    if word.startswith(FORCING_OPTIONS):
        return True
    return FORCING_CLUSTER.match(word) is not None


# Judge one refspec of a push.
def _refspec(spec: str, session: Session) -> str | None:
    if spec.startswith(("+", ":")):
        return f"it forces or deletes: {spec}"
    if "*" in spec or "$" in spec or spec == "tag":
        return f"it may push main or tags: {spec}"
    target = spec.rsplit(":", 1)[-1].removeprefix("refs/")
    return _target(target.removeprefix("heads/"), session)


# Judge what a refspec pushes to.
def _target(target: str, session: Session) -> str | None:
    if target == MAIN or target.startswith("tags/"):
        return f"it pushes to main or a tag: {target}"
    if target in ("HEAD", "@") and _is_on_main(session):
        return "it pushes main"
    tag = f"refs/tags/{target}"
    if _git_says(session.folder, "show-ref", "--verify", tag) is not None:
        return f"it pushes a tag: {target}"
    return None


# Judge git branch.
def _branch(words: list[str], session: Session) -> str | None:
    del session
    forced = BRANCH_FORCES & set(words)
    return "it moves or removes main" if forced and MAIN in words else None


# Judge a command that writes a ref by name.
def _ref(words: list[str], session: Session) -> str | None:
    del session
    return "it moves main" if f"refs/heads/{MAIN}" in words else None


# Judge git config: reading is allowed.
def _config(words: list[str], session: Session) -> str | None:
    del session
    given = set(words)
    if given & EDITING:
        return "it edits the Git settings"
    if given & READING:
        return None
    writes = bool(given & WRITING)
    for index, word in enumerate(words):
        changed = writes or words[index + 1 :]
        if PROTECTED_SETTING.match(word) and changed:
            return f"it changes {word}"
    return None


# Allow reading and verifying tags only.
def _tag(words: list[str], session: Session) -> str | None:
    del session
    if not words:
        return None
    if any(TAG_WRITES.match(word) for word in words):
        return "it makes or removes a tag"
    return None if TAG_READS.match(words[0]) else "it makes a tag"


# Refuse the command that pushes without running the hooks.
def _send_pack(words: list[str], session: Session) -> str | None:
    del words, session
    return "it pushes without the hooks"


JUDGES = {
    "push": _push,
    "commit": _commit,
    "merge": _changes_branch,
    "rebase": _changes_branch,
    "cherry-pick": _changes_branch,
    "revert": _changes_branch,
    "reset": _changes_branch,
    "branch": _branch,
    "update-ref": _ref,
    "symbolic-ref": _ref,
    "config": _config,
    "tag": _tag,
    "send-pack": _send_pack,
}
