# python-kind: library
"""Run one checking agent in a fresh headless Claude session (AGT-4).

The program is named by its place in the user's home folder, and the
child gets a few variables only, so no setting of the caller chooses
another program or switches the agent off.
"""

__all__ = ["BUDGET_USD", "MODEL", "cli_version", "run_agent"]

import json
import os
import pathlib
import pwd
import signal
import subprocess
import time

HOME = pathlib.Path(pwd.getpwuid(os.getuid()).pw_dir)
CLAUDE = str(HOME / ".local" / "bin" / "claude")
MODEL = "claude-sonnet-5-6"
EFFORT = "low"
# One agent cost 0.38 USD on a 92 KB diff in the trial. Five times that
# leaves room for a larger diff and for reading files, and still stops a
# run that goes wrong.
BUDGET_USD = "2.00"
TIMEOUT_SECONDS = 900
VERSION_SECONDS = 60
KEPT = ("HOME", "PATH", "USER", "LOGNAME", "TMPDIR", "SHELL", "LANG")
STDERR_KEPT = 400
SAFE_FLAGS = (
    "-p",
    "--restricted",
    "--safe-mode",
    "--strict-mcp-config",
    "--tools",
    "Read,Grep,Glob",
    "--permission-mode",
    "dontAsk",
    "--permission-prompts",
    "none",
    "--no-session-persistence",
)


def reduced_environment() -> dict[str, str]:
    """Give the child's variables.

    Returns:
        The few it needs to log in and run.
    """
    return {key: os.environ[key] for key in KEPT if key in os.environ}


def cli_version() -> str:
    """Ask the program for its version.

    Returns:
        What it says.
    """
    done = subprocess.run(
        [CLAUDE, "--version"],
        env=reduced_environment(),
        capture_output=True,
        text=True,
        check=True,
        timeout=VERSION_SECONDS,
    )
    return done.stdout.strip()


def command(schema: str, flags: tuple[str, ...]) -> list[str]:
    """Give the command line of one run.

    Args:
        schema: The JSON schema of the answer.
        flags: The options that isolate the session.

    Returns:
        The words.
    """
    return [
        CLAUDE,
        *flags,
        "--model",
        MODEL,
        "--effort",
        EFFORT,
        "--max-budget-usd",
        BUDGET_USD,
        "--output-format",
        "stream-json",
        "--verbose",
        "--json-schema",
        schema,
    ]


def event_of(line: str) -> object:
    """Read one line of output.

    Args:
        line: The line.

    Returns:
        The event, or nothing if the line is not JSON.
    """
    try:
        return json.loads(line)
    except ValueError:
        return None


def last_result(output: str) -> dict[str, object]:
    """Find the result event in the output.

    Args:
        output: One JSON event a line.

    Returns:
        The last result event, or nothing.
    """
    found = {}
    for line in output.splitlines():
        event = event_of(line)
        if isinstance(event, dict) and event.get("type") == "result":
            found = event
    return found


def communicate(
    process: subprocess.Popen[str], prompt: str
) -> tuple[str, str, bool]:
    """Send the prompt and wait, ending the run if it takes too long.

    Args:
        process: The run, leading a process group of its own.
        prompt: What it is asked.

    Returns:
        Its output, its errors and whether it was stopped.
    """
    try:
        output, errors = process.communicate(prompt, timeout=TIMEOUT_SECONDS)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)
        output, errors = process.communicate()
        return output, errors, True
    return output, errors, False


def run_agent(
    prompt: str,
    folder: pathlib.Path,
    schema: str,
    flags: tuple[str, ...] = SAFE_FLAGS,
) -> dict[str, object]:
    """Run one agent and keep what the verdict rests on.

    Args:
        prompt: What it is asked.
        folder: The checkout it may read.
        schema: The JSON schema of its answer.
        flags: Only the planted-fault script gives other ones.

    Returns:
        How it ended, its answer, cost and time.
    """
    start = time.monotonic()
    with subprocess.Popen(
        command(schema, flags),
        cwd=folder,
        env=reduced_environment(),
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        start_new_session=True,
    ) as process:
        output, errors, stopped = communicate(process, prompt)
    kept = {"errors": errors[:STDERR_KEPT], "timed_out": stopped}
    kept["seconds"] = round(time.monotonic() - start, 1)
    return kept | summary(process.returncode, last_result(output))


def summary(status: int, result: dict[str, object]) -> dict[str, object]:
    """Pick out what the verdict rests on.

    Args:
        status: The exit status.
        result: The result event, or nothing.

    Returns:
        How the run ended, its answer and cost.
    """
    return {
        "exit": status,
        "is_error": result.get("is_error"),
        "answer": result.get("structured_output"),
        "subtype": result.get("subtype"),
        "cost_usd": result.get("total_cost_usd"),
        "turns": result.get("num_turns"),
    }
