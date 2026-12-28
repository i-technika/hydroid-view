#!/usr/bin/env python3
"""Run the layout dump on a connected device or emulator, and copy its files into golden/data/.

Usage: python scripts/pull_golden.py [--serial SERIAL] [--skip-run]
Needs adb on PATH, or ANDROID_HOME, or the SDK where Android Studio puts it. golden/README.md says
which device the files are of.
"""

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "golden"
DATA = PROJECT / "data"
PACKAGE = "com.itechnika.hydroid.view.golden"


def find_adb() -> str:
    adb = shutil.which("adb")
    if adb:
        return adb
    sdks = [os.environ.get("ANDROID_HOME"),
            os.path.join(os.environ.get("LOCALAPPDATA", ""), "Android", "Sdk"),
            str(Path.home() / "Library" / "Android" / "sdk"), str(Path.home() / "Android" / "Sdk")]
    for sdk in filter(None, sdks):
        candidate = Path(sdk) / "platform-tools" / ("adb.exe" if os.name == "nt" else "adb")
        if candidate.exists():
            return str(candidate)
    sys.exit("adb not found: add platform-tools to PATH or set ANDROID_HOME")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--serial", help="the device, where there are more")
    parser.add_argument("--skip-run", action="store_true", help="copy what the last run left")
    args = parser.parse_args()
    adb = [find_adb()] + (["-s", args.serial] if args.serial else [])

    if not args.skip_run:
        gradlew = PROJECT / ("gradlew.bat" if os.name == "nt" else "gradlew")
        subprocess.run([str(gradlew), "-p", str(PROJECT), ":app:assembleDebug",
                        ":app:assembleDebugAndroidTest"], check=True)
        apks = PROJECT / "app" / "build" / "outputs" / "apk"
        for apk in (apks / "debug" / "app-debug.apk",
                    apks / "androidTest" / "debug" / "app-debug-androidTest.apk"):
            subprocess.run(adb + ["install", "-r", "-t", str(apk)], check=True)
        output = subprocess.run(
            adb + ["shell", "am", "instrument", "-w",
                   f"{PACKAGE}.test/androidx.test.runner.AndroidJUnitRunner"],
            check=True, stdout=subprocess.PIPE, encoding="utf-8").stdout
        print(output)
        # am itself succeeds whatever the tests do.
        if "OK (" not in output:
            sys.exit("the dump failed")

    names = subprocess.run(adb + ["shell", "run-as", PACKAGE, "ls", "files/golden"], check=True,
                           stdout=subprocess.PIPE, encoding="utf-8").stdout.split()
    if not names:
        sys.exit("no files on the device")
    DATA.mkdir(exist_ok=True)
    for old in DATA.glob("*.txt"):
        old.unlink()
    for name in names:
        data = subprocess.run(adb + ["exec-out", "run-as", PACKAGE, "cat", f"files/golden/{name}"],
                              check=True, stdout=subprocess.PIPE).stdout
        (DATA / name).write_bytes(data)
    print(f"copied {len(names)} files to {DATA.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
