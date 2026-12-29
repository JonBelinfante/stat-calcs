#!/usr/bin/env python3
# python-kind: script
"""Show that only a passing record of the two agents lets a commit by.

Scratch repositories are built with the real scripts and a stand-in for
the agent program. No model is called and the real repository is not
touched.

Usage:
    check_verdict_cases.py

Exit codes:
    0  every case did as it should.
    1  one did not.
"""

from concurrent.futures import ThreadPoolExecutor
import logging
import pathlib
import sys
import tempfile

from verdict_cases import CASES
from verdict_tamper_cases import TAMPER_CASES

EXIT_OK = 0
EXIT_WRONG = 1
WORKERS = 8


def run_case(folder: pathlib.Path, number: int) -> list[str]:
    """Run one case in a folder of its own.

    Args:
        folder: A scratch folder.
        number: The case's place.

    Returns:
        What went wrong.
    """
    case = (CASES + TAMPER_CASES)[number]
    try:
        return case(folder / str(number))
    except (OSError, RuntimeError, KeyError, ValueError) as error:
        return [f"{case.__name__} stopped: {error!r}"]


def main() -> int:
    """Run every case.

    Returns:
        The exit code.
    """
    logging.basicConfig(format="%(message)s")
    with tempfile.TemporaryDirectory() as name:
        folder = pathlib.Path(name)
        cases = CASES + TAMPER_CASES
        numbers = range(len(cases))
        with ThreadPoolExecutor(max_workers=WORKERS) as pool:
            found = list(
                pool.map(run_case, [folder] * len(cases), numbers),
            )
    wrong = []
    for case, problems in zip(cases, found, strict=True):
        if not problems:
            print(f"ok    verdicts: {case.__name__}")
        wrong += problems
    for line in wrong:
        print(f"FAIL  {line}")
    if wrong:
        return EXIT_WRONG
    print(f"PASS  verdict records: {len(cases)} cases")
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
