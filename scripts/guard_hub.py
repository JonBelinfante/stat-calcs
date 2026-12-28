# python-kind: library
"""Decide whether a gh, curl or wget command changes GitHub settings."""

__all__ = ["judge_gh", "judge_web"]

import re

API_HOST = "api.github.com"
# Verbs that several command groups share.
SET, DELETE, EDIT = "set", "delete", "edit"
FORBIDDEN = {
    "pr": {"merge"},
    "repo": {EDIT, DELETE, "rename", "archive", "unarchive", "deploy-key"},
    "secret": {SET, DELETE, "remove"},
    "variable": {SET, DELETE},
    "ssh-key": {"add", DELETE},
    "gpg-key": {"add", DELETE},
    "alias": {SET, "import"},
    "workflow": {"disable", "enable"},
    "release": {"create", EDIT, DELETE},
    "auth": {"login", "logout", "refresh", "token", "setup-git"},
}
FIELD = re.compile(r"-[fF]|--(raw-)?field|--input")
METHOD = re.compile(r"(?:-X|--method=)(.+)")
VALUE_OPTIONS = frozenset(
    {"-H", "--header", "-q", "--jq", "-t", "--template", "--hostname"}
    | {"--cache", "-R", "--repo"}
)
WEB_WRITE = re.compile(
    r"""-X|--request|--method|--post           # names a method
        |-d|--data|-F|--form|--json|-T|--upload  # sends something
    """,
    re.VERBOSE,
)


def judge_gh(words: list[str]) -> str | None:
    """Judge the arguments of one gh command.

    Args:
        words: The words after `gh`.

    Returns:
        Why the command is blocked, or None when it is allowed.
    """
    rest = _skip_options(words)
    if not rest:
        return None
    group, action = rest[0], rest[1] if rest[1:] else ""
    if group == "api":
        return _judge_api(rest[1:])
    if action in FORBIDDEN.get(group, set()):
        return f"gh {group} {action}"
    return _judge_review(group, action, rest)


# Drop the options that stand before the command.
def _skip_options(words: list[str]) -> list[str]:
    rest = list(words)
    while rest and rest[0].startswith("-"):
        if rest.pop(0) in VALUE_OPTIONS and rest:
            rest.pop(0)
    return rest


# Refuse an approval; other reviews are comments.
def _judge_review(group: str, action: str, rest: list[str]) -> str | None:
    approves = {"--approve", "-a"} & set(rest)
    if (group, action) == ("pr", "review") and approves:
        return "it approves a pull request"
    return None


# Allow gh api to read: GET, or a GraphQL query.
def _judge_api(words: list[str]) -> str | None:
    method, fields, endpoint = _read_api(words)
    if endpoint.lstrip("/") == "graphql":
        return _judge_graphql(" ".join(words))
    chosen = (method or ("POST" if fields else "GET")).upper()
    return None if chosen == "GET" else f"gh api {chosen} writes to GitHub"


# Allow a GraphQL request that can be seen to hold no mutation.
def _judge_graphql(text: str) -> str | None:
    hidden = "--input" in text or "=@" in text
    if "mutation" in text or hidden:
        return "it writes through GraphQL"
    return None


# Give the method named, whether fields are sent, and the endpoint.
def _read_api(words: list[str]) -> tuple[str, bool, str]:
    method, fields, endpoint = "", False, ""
    rest = list(words)
    while rest:
        word = rest.pop(0)
        named = _named_method(word, rest)
        method = named or method
        fields = fields or FIELD.match(word) is not None
        if _takes_value(word):
            del rest[:1]
        elif not (named or word.startswith("-")):
            endpoint = endpoint or word
    return method, fields, endpoint


# Say whether the next word belongs to this one.
def _takes_value(word: str) -> bool:
    return word in VALUE_OPTIONS or FIELD.fullmatch(word) is not None


# Give the method this word names, taking its value from what follows.
def _named_method(word: str, rest: list[str]) -> str:
    if word in ("-X", "--method") and rest:
        return rest.pop(0)
    named = METHOD.match(word)
    return named.group(1) if named else ""


def judge_web(words: list[str]) -> str | None:
    """Refuse a write to GitHub's interface by another program.

    Args:
        words: The words after `curl` or `wget`.

    Returns:
        Why the command is blocked, or None when it is allowed.
    """
    github = any(API_HOST in word for word in words)
    writes = any(WEB_WRITE.match(word) for word in words)
    return "it writes to GitHub" if github and writes else None
