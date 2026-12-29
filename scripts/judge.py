#!/usr/bin/env python3
# python-kind: script
"""Run the validation and verification agents on what is staged.

scripts/judge.sh first runs the build scripts on a clean checkout of the
staged tree, then runs this from that checkout. A pass is saved in
records/verdicts and staged, to join the same commit. Every attempt is
kept under .git/stat-attempts.

Usage:
    judge.py --repo DIR --checkout DIR --message FILE

Exit codes:
    0  both agents passed and the record is staged.
    1  a finding is open, or an agent gave no verdict.
    2  nothing was judged.
"""

import argparse
from collections.abc import Sequence
from concurrent.futures import ThreadPoolExecutor
import datetime
import json
import logging
import pathlib
import sys

from judge_agent import cli_version
from judge_agent import MODEL
from judge_agent import run_agent
from judge_prompt import build_prompt
from process_base import Commit
from process_base import file_at
from process_commits import message_problems
from process_plan import tickets
from verdict_digest import digest
from verdict_digest import entries
from verdict_digest import git_output
from verdict_digest import index_state
from verdict_digest import message_hash
from verdict_digest import parents
from verdict_digest import record_path
from verdict_digest import REQUIRED_RULES
from verdict_digest import rules_of
from verdict_outcome import AGENTS
from verdict_outcome import FAIL
from verdict_outcome import Findings
from verdict_outcome import PASS
from verdict_outcome import replay
from verdict_record import VERSION

EXIT_OK = 0
EXIT_BLOCKED = 1
EXIT_REFUSED = 2
ENCODING = "utf-8"
ATTEMPTS = "stat-attempts"
SCHEMA = "scripts/agents/answer.schema.json"
MESSAGE = "message_sha256"
HEAD = "HEAD"
DIGEST = "digest"
AGENT_RUNS = "agents"

logger = logging.getLogger(__name__)


def attempts_file(repository: pathlib.Path, parent: str) -> pathlib.Path:
    """Give where the attempts at the next commit are kept.

    Args:
        repository: The repository.
        parent: The commit they are made on.

    Returns:
        A file outside the tracked tree.
    """
    command = ("rev-parse", "--path-format=absolute", "--git-common-dir")
    common = git_output(repository, *command).strip()
    return pathlib.Path(common) / ATTEMPTS / f"{parent}.json"


def saved_attempts(path: pathlib.Path) -> list[object]:
    """Read the earlier attempts.

    Args:
        path: Their file.

    Returns:
        Them, oldest first.
    """
    if not path.is_file():
        return []
    return json.loads(path.read_text(encoding=ENCODING))


def require_fresh(
    repository: pathlib.Path,
    checkout: pathlib.Path,
    message: str,
    earlier: list[object],
) -> tuple[str, list[str]]:
    """Refuse what may not be judged.

    Args:
        repository: The repository.
        checkout: The checkout of the staged tree.
        message: The commit message.
        earlier: The earlier attempts.

    Returns:
        The digest and parents of what is staged.

    Raises:
        ValueError: If the message is badly formed, the index has moved
            on, or this content has already failed.
    """
    tree, above = index_state(repository)
    name = digest(repository, tree, above)
    head = parents(checkout, HEAD)
    problems = message_problems(
        Commit("", message, {}), set(tickets(checkout))
    )
    if name != digest(checkout, HEAD, head):
        problems.append("what is staged is not what the scripts checked")
    outcomes, _ = replay(earlier)
    if any(
        attempt[DIGEST] == name and outcome == FAIL
        for attempt, outcome in zip(earlier, outcomes, strict=True)
    ):
        problems.append("this content failed a verdict; change it first")
    if problems:
        refusal = "; ".join(problems)
        raise ValueError(refusal)
    return name, above


def run_agents(
    checkout: pathlib.Path, message: str, still: Findings
) -> dict[str, dict[str, object]]:
    """Run both agents at once.

    Args:
        checkout: The checkout they read.
        message: The commit message.
        still: The findings each has open.

    Returns:
        What each run gave.
    """
    schema = file_at(checkout, HEAD, SCHEMA)
    prompts = {
        name: build_prompt(checkout, HEAD, message, still[name], name)
        for name in AGENTS
    }
    with ThreadPoolExecutor(max_workers=len(AGENTS)) as pool:
        runs = {
            name: pool.submit(run_agent, prompts[name], checkout, schema)
            for name in AGENTS
        }
    return {name: run.result() for name, run in runs.items()}


def new_attempt(
    checkout: pathlib.Path, name: str, message: str, earlier: list[object]
) -> dict[str, object]:
    """Make one attempt.

    Args:
        checkout: The checkout of the staged tree.
        name: Its digest.
        message: The commit message.
        earlier: The earlier attempts.

    Returns:
        What to save of it.
    """
    _, still = replay(earlier)
    now = datetime.datetime.now(tz=datetime.UTC)
    return {
        DIGEST: name,
        MESSAGE: message_hash(checkout, message),
        "started": now.isoformat(timespec="milliseconds"),
        "model": MODEL,
        "cli": cli_version(),
        AGENT_RUNS: run_agents(checkout, message, still),
    }


def save_record(
    repository: pathlib.Path,
    checkout: pathlib.Path,
    above: list[str],
    attempts: list[object],
) -> str:
    """Write and stage the record of a pass.

    Args:
        repository: The repository.
        checkout: The checkout that was judged.
        above: The parents the commit will have.
        attempts: Every attempt, the passing one last.

    Returns:
        The record's path.
    """
    last = attempts[-1]
    record = {
        "version": VERSION,
        DIGEST: last[DIGEST],
        "parents": above,
        MESSAGE: last[MESSAGE],
        "scripts": PASS,
        "rules": rules_of(entries(checkout, HEAD), set(REQUIRED_RULES)),
        "attempts": attempts,
    }
    path = record_path(last[DIGEST])
    target = repository / path
    target.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(record, indent=1, sort_keys=True)
    target.write_text(text + "\n", encoding=ENCODING)
    git_output(repository, "add", "--", path)
    return path


def report(
    attempt: dict[str, object], outcome: str, still: Findings
) -> None:
    """Print what an attempt found.

    Args:
        attempt: The attempt.
        outcome: Its outcome.
        still: The findings each agent has open after it.
    """
    for name in AGENTS:
        run = attempt[AGENT_RUNS][name]
        answer = run["answer"] if isinstance(run["answer"], dict) else {}
        print(
            f"note  {name}: verdict {answer.get('verdict')}, exit"
            f" {run['exit']}, error {run['is_error']}, timed out"
            f" {run['timed_out']}, {run['cost_usd']} USD, {run['seconds']} s"
        )
        for key, finding in still[name].items():
            print(f"FAIL  {key}: {json.dumps(finding)}")
        for remark in answer.get("observations") or []:
            print(f"note  {name} observed: {remark}")
    print(f"{'PASS' if outcome == PASS else 'FAIL'}  agents: {outcome}")


def judge(arguments: argparse.Namespace) -> int:
    """Judge what is staged and save the attempt.

    Args:
        arguments: The options.

    Returns:
        The exit code.
    """
    repository = arguments.repo.resolve()
    checkout = arguments.checkout.resolve()
    message = arguments.message.read_text(encoding=ENCODING)
    store = attempts_file(repository, parents(checkout, HEAD)[0])
    attempts = saved_attempts(store)
    name, above = require_fresh(repository, checkout, message, attempts)
    attempts.append(new_attempt(checkout, name, message, attempts))
    store.parent.mkdir(parents=True, exist_ok=True)
    store.write_text(json.dumps(attempts, indent=1), encoding=ENCODING)
    outcomes, still = replay(attempts)
    report(attempts[-1], outcomes[-1], still)
    if outcomes[-1] != PASS:
        print(f"note  the attempt is kept in {store}")
        return EXIT_BLOCKED
    path = save_record(repository, checkout, above, attempts)
    print(f"PASS  record staged: {path}")
    return EXIT_OK


def main(argv: Sequence[str] | None = None) -> int:
    """Read the command line and judge.

    Args:
        argv: The arguments after the program name.

    Returns:
        The exit code.
    """
    parser = argparse.ArgumentParser(description="Run the checking agents.")
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--checkout", type=pathlib.Path, required=True)
    parser.add_argument("--message", type=pathlib.Path, required=True)
    arguments = parser.parse_args(sys.argv[1:] if argv is None else argv)
    logging.basicConfig(format="%(message)s")
    try:
        return judge(arguments)
    except (OSError, RuntimeError, ValueError, KeyError):
        logger.exception("FAIL  nothing was judged")
        return EXIT_REFUSED


if __name__ == "__main__":
    sys.exit(main())
