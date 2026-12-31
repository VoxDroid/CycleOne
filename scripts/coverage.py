#!/usr/bin/env python3
"""Prints the line coverage of the app and every line that no test ran.

Usage: coverage.py <report.json> <result.xcresult> [--require 100]
The report comes from `xcrun xccov view --report --json <result.xcresult>`.
"""
import json
import re
import subprocess
import sys

TARGET = "CycleOne.app"


def main() -> int:
    report_path, result = sys.argv[1:3]
    required = float(sys.argv[4]) if len(sys.argv) > 4 else 0

    with open(report_path, encoding="utf-8") as handle:
        report = json.load(handle)
    app = next(target for target in report["targets"] if target["name"] == TARGET)
    covered, total = app["coveredLines"], app["executableLines"]

    for file in sorted(app["files"], key=lambda item: item["path"]):
        if file["coveredLines"] == file["executableLines"]:
            continue
        print(f'{file["name"]}: {file["coveredLines"]}/{file["executableLines"]}')
        lines = subprocess.run(
            ["xcrun", "xccov", "view", "--archive", "--file", file["path"], result],
            capture_output=True, text=True, check=False,
        ).stdout
        missed = [int(number) for number in re.findall(r"^\s*(\d+): 0\b", lines, re.MULTILINE)]
        if missed:
            print("  not run:", ", ".join(map(str, missed)))
        else:
            # A closure that shares its line with code that did run doesn't show up as a line of its own.
            for part in file["functions"]:
                if part["coveredLines"] < part["executableLines"]:
                    print(f'  not run: {part["name"]} at line {part["lineNumber"]}')

    percent = 100 * covered / total
    print(f"{TARGET}: {percent:.2f}% ({covered}/{total})")
    return 0 if percent >= required else 1


if __name__ == "__main__":
    sys.exit(main())
