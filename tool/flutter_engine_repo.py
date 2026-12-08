#!/usr/bin/env python3
"""Build a local Maven repo for the installed Flutter SDK's Android engine jars.

Why: `flutter build apk` normally downloads io.flutter:*_debug jars from
storage.flutter-io.cn / download.flutter.io. On slow or filtered networks that
download can take tens of minutes. The Flutter SDK cache already contains the
same binaries (`bin/cache/artifacts/engine/android-*/flutter.jar`), so this
script reconstructs the four Maven artifacts and serves them locally:

    FLUTTER_STORAGE_BASE_URL=http://127.0.0.1:8099 flutter build apk --debug

It only reproduces artifacts from the exact installed engine (engine.stamp);
it does not change versions. This is a local build helper, not app runtime code.

Usage:
    python3 tool/flutter_engine_repo.py --out /tmp/dsh-flutter-maven
    python3 tool/flutter_engine_repo.py --out /tmp/dsh-flutter-maven --serve --port 8099
"""
from __future__ import annotations

import argparse
import http.server
import pathlib
import socketserver
import sys
import zipfile

EMBEDDING_DEPS = """    <dependency>
      <groupId>androidx.annotation</groupId>
      <artifactId>annotation</artifactId>
      <version>1.9.1</version>
      <scope>compile</scope>
    </dependency>
    <dependency>
      <groupId>androidx.lifecycle</groupId>
      <artifactId>lifecycle-runtime</artifactId>
      <version>2.10.0</version>
      <scope>compile</scope>
    </dependency>
    <dependency>
      <groupId>androidx.tracing</groupId>
      <artifactId>tracing</artifactId>
      <version>1.2.0</version>
      <scope>compile</scope>
    </dependency>
    <dependency>
      <groupId>com.getkeepsafe.relinker</groupId>
      <artifactId>relinker</artifactId>
      <version>1.4.5</version>
      <scope>compile</scope>
    </dependency>
"""

ARCHS = {
    "armeabi_v7a": "android-arm",
    "arm64_v8a": "android-arm64",
    "x86_64": "android-x64",
}
MODES = {
    "debug": "",
    "profile": "-profile",
    "release": "-release",
}


def flutter_root() -> pathlib.Path:
    import os
    import shutil
    import subprocess

    env = os.environ.get("FLUTTER_ROOT")
    if env:
        return pathlib.Path(env).resolve()
    exe = shutil.which("flutter")
    if exe:
        return pathlib.Path(exe).resolve().parent.parent
    for candidate in (pathlib.Path.home() / "dev" / "flutter", pathlib.Path.home() / "flutter"):
        if (candidate / "bin" / "flutter").exists():
            return candidate.resolve()
    dart = shutil.which("dart")
    if dart:
        return pathlib.Path(dart).resolve().parent.parent
    sys.exit("cannot find Flutter SDK; set FLUTTER_ROOT or put flutter on PATH")


def copy_zip(src: pathlib.Path, dst: pathlib.Path, keep_libs: bool) -> None:
    with zipfile.ZipFile(src) as zin, zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED) as zout:
        for info in zin.infolist():
            is_lib = info.filename.startswith("lib/")
            if is_lib != keep_libs:
                continue
            zout.writestr(info, zin.read(info.filename))


def build(root: pathlib.Path, out: pathlib.Path) -> tuple[str, pathlib.Path]:
    stamp_file = root / "bin" / "cache" / "engine.stamp"
    if not stamp_file.exists():
        sys.exit(f"missing {stamp_file}; run `flutter precache --android` first")
    version = "1.0.0-" + stamp_file.read_text().strip()
    engine = root / "bin" / "cache" / "artifacts" / "engine"
    expected: list[pathlib.Path] = []
    for mode, dir_suffix in MODES.items():
        for dirname in ARCHS.values():
            expected.append(engine / f"{dirname}{dir_suffix}" / "flutter.jar")
    missing = [str(path) for path in expected if not path.exists()]
    if missing:
        sys.exit("missing engine jars:\n  " + "\n  ".join(missing) + "\nrun `flutter precache --android`")

    base = out / "download.flutter.io" / "io" / "flutter"
    for mode, dir_suffix in MODES.items():
        for arch, dirname in ARCHS.items():
            artifact = f"{arch}_{mode}"
            target = base / artifact / version
            target.mkdir(parents=True, exist_ok=True)
            copy_zip(engine / f"{dirname}{dir_suffix}" / "flutter.jar", target / f"{artifact}-{version}.jar", keep_libs=True)
            (target / f"{artifact}-{version}.pom").write_text(
                f"""<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <groupId>io.flutter</groupId>
  <artifactId>{artifact}</artifactId>
  <version>{version}</version>
  <packaging>jar</packaging>
</project>
"""
            )

        embedding = base / f"flutter_embedding_{mode}" / version
        embedding.mkdir(parents=True, exist_ok=True)
        copy_zip(
            engine / f"android-arm64{dir_suffix}" / "flutter.jar",
            embedding / f"flutter_embedding_{mode}-{version}.jar",
            keep_libs=False,
        )
        (embedding / f"flutter_embedding_{mode}-{version}.pom").write_text(
            f"""<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <groupId>io.flutter</groupId>
  <artifactId>flutter_embedding_{mode}</artifactId>
  <version>{version}</version>
  <packaging>jar</packaging>
  <dependencies>
{EMBEDDING_DEPS}  </dependencies>
</project>
"""
        )
    return version, out


def serve(out: pathlib.Path, port: int) -> None:
    class Handler(http.server.SimpleHTTPRequestHandler):
        def __init__(self, *args, **kwargs):
            super().__init__(*args, directory=str(out), **kwargs)

        def log_message(self, fmt: str, *args) -> None:
            print("maven:", fmt % args, file=sys.stderr)

    with socketserver.TCPServer(("127.0.0.1", port), Handler) as httpd:
        print(f"serving {out} at http://127.0.0.1:{port}", file=sys.stderr)
        httpd.serve_forever()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=pathlib.Path, default=pathlib.Path("/tmp/dsh-flutter-maven"))
    parser.add_argument("--serve", action="store_true")
    parser.add_argument("--port", type=int, default=8099)
    args = parser.parse_args()
    version, out = build(flutter_root(), args.out)
    print(f"built io.flutter engine {version} in {out}")
    if args.serve:
        serve(out, args.port)


if __name__ == "__main__":
    main()
