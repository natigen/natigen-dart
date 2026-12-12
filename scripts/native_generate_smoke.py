#!/usr/bin/env python3
"""Exercise C generation through the native natigen-dart worker (P8-4).

ffigen used to search for a dart executable forever when running from a native
binary. Compile the worker, remove Dart from PATH, send a JSON request, and
require it to return generated bindings before the timeout.

Needs a Dart SDK, libclang (Xcode or libclang-dev), and a C compiler.
Usage: python3 scripts/native_generate_smoke.py [--timeout SECONDS]
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def host_platform() -> str:
    return {"darwin": "macos", "win32": "windows"}.get(sys.platform, "linux")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--timeout", type=int, default=180)
    timeout = ap.parse_args().timeout
    dart = shutil.which("dart")
    if not dart:
        print("dart not found on PATH", file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory(prefix="natigen_dart_smoke_") as tmp:
        tmp = Path(tmp)
        bundle = tmp / "bundle"
        subprocess.run(
            [dart, "build", "cli", "-t", "bin/natigen_dart.dart", "-o", str(bundle)],
            cwd=ROOT / "packages" / "natigen_dart",
            check=True,
        )
        project = tmp / "project"
        (project / "c").mkdir(parents=True)
        shutil.copy(ROOT / "fixtures/c/geometry/geometry.h", project / "c")
        (project / "pubspec.yaml").write_text(
            "name: smoke_bind\nenvironment: {sdk: ^3.13.0}\n"
        )
        request = {
            "contract_version": 1,
            "base_dir": project.resolve().as_posix(),
            "name": "smoke_bind",
            "output": "lib/src/generated",
            "facade": {"library": "lib/smoke_bind.dart"},
            "platforms": {
                host_platform(): {"driver": "c", "headers": ["c/geometry.h"]},
            },
        }
        # The native binary must run without a Dart SDK on PATH.
        if sys.platform == "win32":
            executable = "natigen_dart.exe"
            system_path = str(Path(os.environ["SystemRoot"]) / "System32")
        else:
            executable = "natigen_dart"
            system_path = os.pathsep.join(["/usr/bin", "/bin"])
        env = dict(os.environ, PATH=system_path)
        try:
            result = subprocess.run(
                [str(bundle / "bundle" / "bin" / executable), "--worker"],
                input=json.dumps(request) + "\n",
                cwd=project,
                env=env,
                timeout=timeout,
                capture_output=True,
                encoding="utf-8",
            )
        except subprocess.TimeoutExpired:
            print(f"FAIL: native worker did not finish in {timeout}s (P8-4)")
            return 1
        if result.returncode != 0:
            print(result.stdout + result.stderr)
            print(f"FAIL: native worker exited {result.returncode}")
            return 1
        try:
            response = json.loads(result.stdout)
        except json.JSONDecodeError as error:
            print(f"FAIL: native worker returned invalid JSON: {error}")
            return 1
        if not isinstance(response, dict) or response.get("contract_version") != 1:
            print("FAIL: native worker returned an invalid contract version")
            return 1
        files = response.get("files")
        if not isinstance(files, list) or not any(
            isinstance(item, dict)
            and isinstance(item.get("path"), str)
            and item["path"].startswith("lib/src/generated/")
            and item["path"].endswith(".g.dart")
            and isinstance(item.get("content"), str)
            and item["content"].strip()
            for item in files
        ):
            print("FAIL: native worker did not return a generated binding")
            return 1
        if (project / "lib").exists():
            print("FAIL: native worker wrote into the project instead of returning files")
            return 1
        print("OK: native worker returned a binding without modifying the project")
        return 0


if __name__ == "__main__":
    sys.exit(main())
