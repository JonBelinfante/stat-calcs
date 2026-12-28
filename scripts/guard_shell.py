# python-kind: library
"""Split a shell command line into the simple commands it would run."""

__all__ = ["simple_commands"]

from collections.abc import Iterator
import re
import shlex

PUNCTUATION = ";&|()<>\n"
REDIRECTS = frozenset("<>")
SHELLS = frozenset({"bash", "sh", "zsh"})
MAX_DEPTH = 3
# A shell, then its flag, then the text it runs.
SHELL_WORDS = 3
HEREDOC = re.compile(
    r"""(<<-?[ \t]*(["']?)(\w+)\2[^\n]*)   # the opening line
        \n.*?\n[ \t]*\3(?=\n|$)            # the body and the end word
    """,
    re.VERBOSE | re.DOTALL,
)
COMMENT_LINE = re.compile(r"(?m)^[ \t]*#.*$")
COMMAND_FLAG = re.compile(r"-[a-z]*c$")
SUBSTITUTION = re.compile(r"\$\((.*)\)|`([^`]*)`", re.DOTALL)


def simple_commands(text: str, depth: int = 0) -> Iterator[list[str]]:
    """Give the words of each simple command, nested ones included.

    Args:
        text: The command line.
        depth: How far inside other commands this text is.

    Yields:
        The words of one command.

    Raises:
        ValueError: The text cannot be read, or nests too deeply.
    """
    if depth > MAX_DEPTH:
        raise ValueError("commands are nested too deeply")
    for words in _split(text):
        yield words
        for inner in _inner_texts(words):
            yield from simple_commands(inner, depth + 1)


# Give the words between the separators of one command line.
def _split(text: str) -> Iterator[list[str]]:
    joined = text.replace("\\\n", " ")
    bare = COMMENT_LINE.sub("", HEREDOC.sub(r"\1", joined))
    lexer = shlex.shlex(bare, posix=True, punctuation_chars=PUNCTUATION)
    lexer.whitespace = " \t\r"
    lexer.whitespace_split = True
    lexer.commenters = ""
    words: list[str] = []
    for part in [*lexer, ";"]:
        if not set(part) <= set(PUNCTUATION):
            words.append(part)
        elif not set(part) & REDIRECTS and words:
            yield words
            words = []


# Say whether three words are a shell, its command flag and a text.
def _runs_text(words: list[str]) -> bool:
    if len(words) < SHELL_WORDS:
        return False
    shell = words[0].rsplit("/", 1)[-1] in SHELLS
    return shell and COMMAND_FLAG.match(words[1]) is not None


# Give the text that a word of a command would run as a command.
def _inner_texts(words: list[str]) -> Iterator[str]:
    for index, word in enumerate(words):
        if _runs_text(words[index : index + SHELL_WORDS]):
            yield words[index + SHELL_WORDS - 1]
        if word == "eval":
            yield " ".join(words[index + 1 :])
        for match in SUBSTITUTION.finditer(word):
            yield match.group(1) or match.group(2) or ""
