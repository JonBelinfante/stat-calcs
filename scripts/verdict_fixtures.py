# python-kind: library
"""A scratch repository whose judge runs a stand-in agent.

The real scripts are copied, and in the copy only, the line that names
the agent program is pointed at the stand-in. No model is called.
"""

__all__ = ["Scratch", "behaviour", "make"]

from dataclasses import dataclass
import json
import pathlib
import shutil
import subprocess
import sys

from process_base import run_git
from process_fixtures import commit_all
from verdict_digest import index_state

SCRIPTS = pathlib.Path(__file__).resolve().parent
ENCODING = "utf-8"
TIMEOUT_SECONDS = 120
OWNER_ONLY = 0o700
PROGRAM_LINE = 'CLAUDE = str(HOME / ".local" / "bin" / "claude")'
TIME_LINE = "TIMEOUT_SECONDS = 900"
SHORT_TIME = "TIMEOUT_SECONDS = 10"
AGENTS = ("validation", "verification")
CHECKOUT = "checkout"
BRANCH = "build"
QUIET = "--quiet"
MESSAGE = (
    "AS-01: planted\n\nWhy: to test.\nRequirements: QUA-1 to QUA-2\n"
    "Verification: none.\n"
)
FILES = {
    "SPEC.md": (
        "### 16.1 Increment 0\n\n**AS-01 Planted**\n\n"
        "- Depends on: nothing\n\n## Rules\n\n"
        "- **QUA-1** First planted rule.\n- **QUA-2** Second planted rule.\n"
    ),
    "CONSTITUTION.md": "| ART-1 | Planted article. |\n",
    "DEVIATIONS.md": "# Deviations\n",
    "config/tickets.json": '{"added": {}, "split": {}}\n',
    "docs/REVIEW-CHECKLIST.md": "# Checklist\n",
}
STAND_IN = """#!{python}
import json, os, pathlib, sys, time
here = pathlib.Path(__file__).resolve().parent
if "--version" in sys.argv:
    print("stand-in")
    sys.exit(0)
prompt = sys.stdin.read()
name = "validation" if "# Validation agent" in prompt else "verification"
(here / (name + ".prompt")).write_text(prompt)
seen = dict(argv=sys.argv[1:], env=sorted(os.environ))
(here / (name + ".seen")).write_text(json.dumps(seen))
plan = json.loads((here / "behaviour.json").read_text())[name]
time.sleep(plan.get("sleep", 0))
if "raw" in plan:
    print(plan["raw"])
else:
    event = dict(type="result", subtype="success", is_error=plan["is_error"])
    if plan["answer"] is not None:
        event["structured_output"] = plan["answer"]
    print(json.dumps(event))
sys.exit(plan["exit"])
"""


@dataclass
class Scratch:
    """One planted repository with a change staged.

    Attributes:
        work: The folder holding everything.
        repo: The repository.
    """

    work: pathlib.Path
    repo: pathlib.Path

    def write(self, path: str, text: str) -> None:
        """Write and stage a file.

        Args:
            path: The file in the repository.
            text: Its content.
        """
        target = self.repo / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding=ENCODING)
        run_git(self.repo, "add", "--force", "--", path)

    def checkout(self) -> pathlib.Path:
        """Check out what is staged, as scripts/judge.sh does.

        Returns:
            A fresh clone at a commit holding the staged tree.

        Raises:
            RuntimeError: If it cannot be made.
        """
        tree, above = index_state(self.repo)
        words = ["-c", "user.name=p", "-c", "user.email=p@invalid"]
        words += ["commit-tree", tree, "-m", "candidate"]
        for parent in above:
            words += ["-p", parent]
        status, commit = run_git(self.repo, *words)
        target = self.work / CHECKOUT
        shutil.rmtree(target, ignore_errors=True)
        clone = ("clone", QUIET, "--no-checkout", ".", str(target))
        status |= run_git(self.repo, *clone)[0]
        status |= run_git(target, CHECKOUT, QUIET, commit.strip())[0]
        if status != 0:
            failed = "the checkout could not be made"
            raise RuntimeError(failed)
        return target

    def script(self, checkout: pathlib.Path, *words: str) -> tuple[int, str]:
        """Run one of the copied scripts from a checkout.

        Args:
            checkout: Where to take it from.
            *words: The script and its arguments.

        Returns:
            The exit status and the output.
        """
        program = str(checkout / "scripts" / words[0])
        done = subprocess.run(
            [sys.executable, "-E", "-s", "-B", program, *words[1:]],
            capture_output=True,
            text=True,
            check=False,
            timeout=TIMEOUT_SECONDS,
        )
        return done.returncode, done.stdout + done.stderr

    def judge(self, message: str = MESSAGE) -> tuple[int, str]:
        """Run the judge on what is staged.

        Args:
            message: The commit message.

        Returns:
            The exit status and the output.
        """
        checkout = self.checkout()
        path = self.work / "message"
        path.write_text(message, encoding=ENCODING)
        return self.script(
            checkout,
            "judge.py",
            f"--repo={self.repo}",
            f"--{CHECKOUT}={checkout}",
            f"--message={path}",
        )


def behaviour(scratch: Scratch, **plans: dict[str, object]) -> None:
    """Say what the stand-in does next.

    Args:
        scratch: The repository.
        **plans: For an agent, what differs from a clean pass.
    """
    clean = {"exit": 0, "is_error": False}
    answer = {"verdict": "pass", "findings": [], "observations": []}
    answer["earlier"] = []
    chosen = {
        name: clean | {"answer": answer} | plans.get(name, {})
        for name in AGENTS
    }
    target = scratch.work / "behaviour.json"
    target.write_text(json.dumps(chosen), encoding=ENCODING)


def copy_scripts(scratch: Scratch, stand_in: pathlib.Path) -> None:
    """Copy the scripts in, with the stand-in as the agent program.

    Args:
        scratch: The repository.
        stand_in: The program.

    Raises:
        RuntimeError: If a line to replace is not there.
    """
    paths = [*SCRIPTS.glob("*.py"), *(SCRIPTS / "agents").iterdir()]
    for path in paths:
        if not path.is_file():
            continue
        text = path.read_text(encoding=ENCODING)
        if path.name == "judge_agent.py":
            if PROGRAM_LINE not in text or TIME_LINE not in text:
                missing = "the agent program cannot be replaced"
                raise RuntimeError(missing)
            program = str(stand_in)
            text = text.replace(PROGRAM_LINE, f"CLAUDE = {program!r}")
            text = text.replace(TIME_LINE, SHORT_TIME)
        scratch.write(f"scripts/{path.relative_to(SCRIPTS)}", text)


def make(work: pathlib.Path) -> Scratch:
    """Make a repository with one commit and one change staged.

    Args:
        work: An empty folder.

    Returns:
        The repository.
    """
    scratch = Scratch(work, work / "repo")
    scratch.repo.mkdir(parents=True)
    run_git(scratch.repo, "init", QUIET, f"--initial-branch={BRANCH}")
    stand_in = work / "stand-in"
    stand_in.write_text(
        STAND_IN.replace("{python}", sys.executable), encoding=ENCODING
    )
    stand_in.chmod(OWNER_ONLY)
    for path, text in FILES.items():
        scratch.write(path, text)
    copy_scripts(scratch, stand_in)
    commit_all(scratch.repo, "first")
    scratch.write("docs/change.md", "first change\n")
    behaviour(scratch)
    return scratch
