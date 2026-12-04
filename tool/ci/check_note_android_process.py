#!/usr/bin/env python3
"""Draft: hosted shell-UID Android execution of the same-job Note JIT backend.

Do not execute locally. Standard library only. This draft creates no emulator,
installs no package, resolves no dependencies, and downloads no artifact. Invoke
once inside each successive emulator action, after probe_note_runtime.py in the
same job. The existing renderer package configuration must already exist.

Reviewed workflow input supplied by Main:
  ReactiveCircus/android-emulator-runner@
    a421e43855164a8197daf9d8d40fe71c6996bb0d
  api29:      system-images;android-29;google_apis;x86_64, PAGE_SIZE=4096
  api35-16k:  system-images;android-35;google_apis_ps16k;x86_64, PAGE_SIZE=16384

Example (ON GITHUB ONLY; run once in each successive emulator step):
  python3 tool/ci/check_note_android_process.py \
    --evidence "$GITHUB_WORKSPACE/work/qflistudio-note/build/ci/runtime-probe/evidence" \
    --expected-api 29 --expected-page-size 4096 \
    --image-package 'system-images;android-29;google_apis;x86_64'

  python3 tool/ci/check_note_android_process.py \
    --evidence "$GITHUB_WORKSPACE/work/qflistudio-note/build/ci/runtime-probe/evidence" \
    --expected-api 35 --expected-page-size 16384 \
    --image-package 'system-images;android-35;google_apis_ps16k;x86_64'

The hosted working directory supplies the Note checkout. The helper infers Dart
and host-SDK roots from same-run compiler/provenance records. Optional --note-root,
--dart-root, --host-sdk, --android-sdk, --serial and --adb allow explicit hosted
workflow paths and device selection. Every override is checked against the
recorded source evidence.

The runtime/Kernel subjects come from stage/provenance-x86_64.json, cross-bound
against elf-x86_64.json, renderer-kernel-x86_64.json and same-job source records.
The embedded Dart bridge imports the existing corpus and framing/literal-oracle
functions. It does not compile or replace the Android backend.

Scope: source-built x86_64 dartvm + linked application Kernel, shell UID 2000.
Not Next UID, not a two-APK gate, not installed-native-directory execution, not
arm64 execution, product integration, HTTP startup, or runtime/release acceptance.

This source draft has not been built, executed, linted or tested locally.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import selectors
import shlex
import shutil
import signal
import struct
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import BinaryIO

DART_REF = "fa8c1270c374c1346931583a17c3b7f278d3822d"
FLUTTER_REF = "ae9b586f34a8443573f82ef57c3bf914a908cbf7"
CONTRACT_REF = "67b384e0be946af43796852ceb920f15ee0b5c42"
EMULATOR_ACTION_REF = "a421e43855164a8197daf9d8d40fe71c6996bb0d"
REQUIRED_CASES = {"C%02d" % i for i in range(1, 9)} | {"BOM01"}
MAX_OUTPUT = 128 * 1024 * 1024
MAX_ERROR = 64 * 1024
MAX_REQUEST = 8 + 2 * 1024 * 1024 + 32 * 1024 * 1024
CHUNK = 64 * 1024
SAFE_ID = re.compile(r"[A-Z][A-Z0-9_]{0,31}\Z")
CANCELLED = False


class ProbeError(RuntimeError):
    pass


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ProbeError(message)


def cancelled() -> None:
    if CANCELLED:
        raise ProbeError("workflow cancellation requested")


def on_signal(_number: int, _frame: object) -> None:
    global CANCELLED
    CANCELLED = True


def utc() -> str:
    return datetime.now(timezone.utc).isoformat()


def sha(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(CHUNK), b""):
            h.update(block)
    return h.hexdigest()


def identity(path: Path, nonempty: bool = True) -> dict:
    require(path.is_file() and not path.is_symlink(), "missing/linked file: %s" % path)
    size = path.stat().st_size
    require(not nonempty or size > 0, "empty file: %s" % path)
    return {"path": str(path.resolve()), "bytes": size, "sha256": sha(path)}


def verify_file(path: Path, record: dict) -> dict:
    actual = identity(path)
    require(actual["bytes"] == record["bytes"] and actual["sha256"] == record["sha256"],
            "file identity mismatch: %s" % path)
    return actual


def load_json(path: Path) -> dict:
    require(path.is_file() and path.stat().st_size <= 8 * 1024 * 1024,
            "missing/oversized JSON record: %s" % path)
    value = json.loads(path.read_text(encoding="utf-8"))
    require(isinstance(value, dict), "expected JSON object: %s" % path)
    return value


def write_json(path: Path, value: dict) -> None:
    path.write_text(json.dumps(value, indent=2, ensure_ascii=True) + "\n", encoding="utf-8")


def confined(root: Path, relative: str) -> Path:
    rel = PurePosixPath(relative)
    require(not rel.is_absolute() and rel.parts and all(p not in (".", "..") for p in rel.parts),
            "non-relative inventory path: %r" % relative)
    candidate = root.joinpath(*rel.parts)
    require(not candidate.is_symlink(), "linked inventory member: %s" % candidate)
    resolved = candidate.resolve()
    require(resolved.is_relative_to(root.resolve()), "inventory path escaped its evidence root")
    return resolved


def read_bytes(path: Path, maximum: int) -> bytes:
    require(path.is_file() and path.stat().st_size <= maximum, "missing/oversized data: %s" % path)
    return path.read_bytes()


@dataclass
class Capture:
    stream: BinaryIO
    limit: int
    count: int = 0
    overflow: bool = False

    def add(self, block: bytes) -> None:
        remaining = max(0, self.limit - self.count)
        if remaining:
            self.stream.write(block[:remaining])
        self.count += len(block)
        self.overflow |= self.count > self.limit


class Pipes:
    """POSIX binary pipes; one selector drains both outputs while sending input.

    stdout/stderr storage is capped even after a child exceeds its limit. Neither
    a text wrapper nor a host shell touches the request or response bytes.
    """

    def __init__(self, argv: list[str], out: Capture, err: Capture, cwd: Path | None = None):
        self.started = time.monotonic()
        self.p = subprocess.Popen(argv, cwd=cwd, stdin=subprocess.PIPE,
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                  shell=False, text=False, bufsize=0, start_new_session=True)
        self.sel = selectors.DefaultSelector()
        self.out, self.err = out, err
        self.pending = memoryview(b"")
        self.close_after_send = False
        self.stdin_error: str | None = None
        self.readers: set[str] = set()
        for name, stream in (("out", self.p.stdout), ("err", self.p.stderr)):
            assert stream is not None
            os.set_blocking(stream.fileno(), False)
            self.sel.register(stream, selectors.EVENT_READ, name)
            self.readers.add(name)
        assert self.p.stdin is not None
        os.set_blocking(self.p.stdin.fileno(), False)

    def close_input(self) -> None:
        stream = self.p.stdin
        if stream is not None and not stream.closed:
            try:
                self.sel.unregister(stream)
            except KeyError:
                pass
            stream.close()

    def stop_writing(self) -> None:
        self.pending = memoryview(b"")
        if self.p.stdin is not None and not self.p.stdin.closed:
            try:
                self.sel.unregister(self.p.stdin)
            except KeyError:
                pass

    def send(self, data: bytes, close: bool = True) -> None:
        require(not self.pending, "another stdin write is pending")
        require(self.p.stdin is not None and not self.p.stdin.closed, "stdin already closed")
        self.pending, self.close_after_send = memoryview(data), close
        if data:
            self.sel.register(self.p.stdin, selectors.EVENT_WRITE, "in")
        elif close:
            self.close_input()

    def step(self, seconds: float = 0.05) -> None:
        for key, _event in self.sel.select(max(0.0, seconds)):
            if key.data == "in":
                try:
                    written = os.write(key.fd, self.pending[:CHUNK])
                    self.pending = self.pending[written:]
                except BlockingIOError:
                    continue
                except BrokenPipeError:
                    self.stdin_error = "broken pipe while writing request"
                    self.pending = memoryview(b"")
                    self.close_input()
                if not self.pending and self.p.stdin is not None and not self.p.stdin.closed:
                    self.sel.unregister(self.p.stdin)
                    if self.close_after_send:
                        self.close_input()
            else:
                try:
                    block = os.read(key.fd, CHUNK)
                except BlockingIOError:
                    continue
                if block:
                    (self.out if key.data == "out" else self.err).add(block)
                else:
                    self.sel.unregister(key.fileobj)
                    key.fileobj.close()
                    self.readers.remove(key.data)
        self.p.poll()  # waitpid(WNOHANG), so an observed local exit is reaped.

    @property
    def done(self) -> bool:
        return self.p.poll() is not None and not self.readers

    @property
    def problem(self) -> str | None:
        if self.out.overflow or self.err.overflow:
            return "subprocess exceeded bounded output capture"
        return self.stdin_error

    def dispose(self) -> None:
        self.close_input()
        for stream in (self.p.stdout, self.p.stderr):
            if stream is not None and not stream.closed:
                stream.close()
        self.sel.close()

    def force_local_reap(self) -> None:
        """This only cleans the host client, never proves remote termination."""
        try:
            os.killpg(self.p.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        deadline = time.monotonic() + 2.0
        while not self.done and time.monotonic() < deadline:
            self.step(0.025)
        try:
            self.p.wait(timeout=max(0.05, deadline - time.monotonic()))
        except subprocess.TimeoutExpired as error:
            raise ProbeError("local child could not be reaped") from error
        finally:
            self.dispose()


def small(argv: list[str], timeout: float = 3.0, cwd: Path | None = None,
          check_cancel: bool = True, limit: int = 256 * 1024) -> tuple[int, bytes, bytes]:
    out, err = io.BytesIO(), io.BytesIO()
    process = Pipes(argv, Capture(out, limit), Capture(err, MAX_ERROR), cwd)
    process.send(b"")
    deadline = process.started + timeout
    try:
        while not process.done:
            if check_cancel:
                cancelled()
            require(time.monotonic() < deadline, "command deadline exceeded: %s" % argv[0])
            require(process.problem is None, process.problem or "pipe failure")
            process.step(min(0.05, max(0.0, deadline - time.monotonic())))
        require(process.problem is None, process.problem or "pipe failure")
        return int(process.p.returncode), out.getvalue(), err.getvalue()
    finally:
        if not process.done:
            process.force_local_reap()
        else:
            process.dispose()


# Reuse the actual Dart corpus, framing and literal assertions. Absolute file
# imports let this hosted-generated source live entirely under the evidence dir.
DART_BRIDGE = r'''
import 'dart:convert';
import 'dart:io';
import @@CORPUS@@ as corpus;
import @@CHECKER@@ as host;
import @@RENDERER@@;

Future<void> main(List<String> args) async {
  corpus.require(Platform.environment['GITHUB_ACTIONS'] == 'true' &&
      Platform.environment['RUNNER_ENVIRONMENT'] == 'github-hosted', 'Hosted only.');
  corpus.require(args.length == 2, 'Expected export|verify and evidence directory.');
  final root = Directory(args[1]);
  final fixtures = Directory('${root.path}/fixtures');
  final rows = <Map<String, Object>>[];
  if (args[0] == 'export') await fixtures.create();
  corpus.require(args[0] == 'export' || args[0] == 'verify', 'Unknown bridge mode.');
  for (final fixture in corpus.corpus) {
    corpus.require(RegExp(r'^[A-Z][A-Z0-9_]{0,31}$').hasMatch(fixture.id), 'Unsafe case id.');
    final direct = MarkdownSnapshotRenderer.render(source: fixture.source,
        entry: fixture.entry, admittedAssets: fixture.admittedAssets);
    final metadata = <String, Object>{'schema': 1, 'title': direct.title,
      'entry': direct.entry, 'assets': direct.assets.map((asset) =>
        <String, String>{'path': asset.path, 'url': asset.url}).toList(growable: false)};
    corpus.checkCorpus(fixture, Map<String, dynamic>.from(metadata), direct.bytes);
    final request = host.request(fixture.source, fixture.entry, fixture.admittedAssets);
    final expected = host.frame(utf8.encode(jsonEncode(metadata)), direct.bytes);
    if (args[0] == 'export') {
      await File('${fixtures.path}/${fixture.id}.request.bin').writeAsBytes(request, flush: true);
      await File('${fixtures.path}/${fixture.id}.expected.bin').writeAsBytes(expected, flush: true);
    } else {
      final original = await File('${fixtures.path}/${fixture.id}.request.bin').readAsBytes();
      final recorded = await File('${fixtures.path}/${fixture.id}.expected.bin').readAsBytes();
      final actual = await File('${root.path}/cases/${fixture.id}/stdout.bin').readAsBytes();
      corpus.require(host.sameBytes(request, original), '${fixture.id}: request changed');
      corpus.require(host.sameBytes(expected, recorded), '${fixture.id}: reference changed');
      corpus.require(host.sameBytes(actual, expected), '${fixture.id}: binary response differs');
      final (decoded, html) = host.decodeResponse(actual);
      corpus.checkCorpus(fixture, Map<String, dynamic>.from(decoded), html);
    }
    rows.add({'id': fixture.id, 'requestBytes': request.length,
      'expectedBytes': expected.length});
  }
  final result = <String, Object>{
    'schemaVersion': 1,
    'mode': args[0],
    'cases': rows,
  };
  final encoded = '${jsonEncode(result)}\n';
  await File('${root.path}/fixture-manifest.json').writeAsString(encoded, flush: true);
  await File('${root.path}/host-${args[0]}.json').writeAsString(encoded, flush: true);
  stdout.writeln('Existing corpus ${args[0]} completed: ${rows.length} cases.');
}
'''


# A real supervisor retains the child and calls wait. Save the input in the
# parent: mksh replaces background stdin with /dev/null before child redirections.
# All bookkeeping uses files, never the backend's binary stdout/stderr channel.
REMOTE_SUPERVISOR = r'''#!/system/bin/sh
set -u
root=$1
caseid=$2
case "$caseid" in @@IDS@@|CANCEL) ;; *) exit 126 ;; esac
[ "$(id -u)" = 2000 ] || exit 126
umask 077
cd "$root" || exit 126
export HOME="$root/home" TMPDIR="$root/tmp"
start_of() {
  _stat=
  IFS= read -r _stat < "/proc/$1/stat" || return 1
  _tail=${_stat##*) }
  set -- $_tail
  [ "$#" -ge 20 ] || return 1
  shift 19
  printf '%s' "$1"
}
parent=$$
parent_start=$(start_of "$parent") || exit 126
printf '%s %s\n' "$parent" "$parent_start" > "$root/control/$caseid.parent.tmp"
mv "$root/control/$caseid.parent.tmp" "$root/control/$caseid.parent" || exit 126
child=
interrupted=0
on_signal() {
  interrupted=1
  if [ -n "$child" ]; then kill -TERM "$child" 2>/dev/null || :; fi
}
trap on_signal HUP INT TERM
while [ ! -f "$root/control/$caseid.go" ]; do
  if [ "$interrupted" = 1 ] || [ -f "$root/control/$caseid.abort" ]; then exit 125; fi
  sleep 0.05
done
[ ! -f "$root/control/$caseid.abort" ] || exit 125
exec 3<&0 || exit 126
"$root/dartvm" "$root/backend.dill" <&3 3<&- &
child=$!
exec 3<&-
child_start=$(start_of "$child" 2>/dev/null) || child_start=0
printf '%s %s\n' "$child" "$child_start" > "$root/control/$caseid.child.tmp"
mv "$root/control/$caseid.child.tmp" "$root/control/$caseid.child" || :
while :; do
  wait "$child"
  code=$?
  # A trapped signal can interrupt wait without reaping. Retry for the same
  # still-existing child identity, not for an unrelated reused PID.
  now=$(start_of "$child" 2>/dev/null) || now=
  if [ "$child_start" != 0 ] && [ "$now" = "$child_start" ]; then continue; fi
  break
done
printf '%s %s %s waited\n' "$child" "$child_start" "$code" > "$root/control/$caseid.exit.tmp"
mv "$root/control/$caseid.exit.tmp" "$root/control/$caseid.exit" || exit 126
exit "$code"
'''


@dataclass(frozen=True)
class RemoteId:
    pid: int
    start: int


def proc_stat(raw: bytes) -> dict:
    closing = raw.rfind(b") ")
    require(closing >= 0, "invalid /proc stat")
    tail = raw[closing + 2:].split()
    require(len(tail) >= 20, "truncated /proc stat")
    return {"pid": int(raw.split(b" ", 1)[0]), "state": tail[0].decode("ascii"),
            "ppid": int(tail[1]), "start": int(tail[19])}


class Adb:
    def __init__(self, binary: str, serial: str):
        require(re.fullmatch(r"emulator-[0-9]+", serial) is not None, "dedicated emulator serial required")
        self.prefix = [binary, "-s", serial]
        self.serial = serial
        self.commands: list[dict] = []

    def call(self, args: list[str], timeout: float = 3.0, cleanup: bool = False) -> tuple[int, bytes, bytes]:
        result = small(self.prefix + args, timeout=timeout, check_cancel=not cleanup)
        self.commands.append({"args": args, "returncode": result[0],
                              "stdoutBytes": len(result[1]), "stderrBytes": len(result[2]),
                              "stderrTail": result[2][-4096:].decode("utf-8", "replace")})
        return result

    def shell(self, script: str, timeout: float = 3.0, cleanup: bool = False,
              allowed: tuple[int, ...] = (0,)) -> bytes:
        command = "exec /system/bin/sh -c " + shlex.quote(script)
        code, out, err = self.call(["shell", "-T", "-e", "none", "-n", command], timeout, cleanup)
        require(code in allowed and not err,
                "ADB control failed (%s): %s" % (code, err[-4096:].decode("utf-8", "replace")))
        return out

    def text(self, script: str) -> str:
        return self.shell(script).decode("utf-8", "strict").strip()

    def marker(self, root: str, case: str, kind: str, cleanup: bool = False,
               timeout: float = 3.0) -> bytes:
        path = shlex.quote(root + "/control/" + case + "." + kind)
        return self.shell("if [ -f %s ]; then cat %s; else exit 44; fi" % (path, path),
                          timeout, cleanup, (0, 44)).strip()

    def process(self, who: RemoteId, cleanup: bool = False, timeout: float = 3.0) -> dict | None:
        p = who.pid
        raw = self.shell(
            "if [ ! -d /proc/{p} ]; then exit 44; fi; "
            "printf 'STAT\\n'; cat /proc/{p}/stat || exit 45; "
            "printf '\\nSTATUS\\n'; cat /proc/{p}/status || exit 45; "
            "printf '\\nCMDLINE\\n'; cat /proc/{p}/cmdline || exit 45".format(p=p),
            timeout, cleanup, (0, 44, 45))
        if not raw:
            return None
        try:
            stat, rest = raw.removeprefix(b"STAT\n").split(b"\nSTATUS\n", 1)
            status, command = rest.split(b"\nCMDLINE\n", 1)
            info = proc_stat(stat)
        except (ValueError, IndexError) as error:
            # Distinguish a confirmed disappearance from an unreadable identity.
            absent = self.shell("[ ! -d /proc/%d ]" % p, timeout, cleanup, (0, 1))
            require(not absent, "unexpected process absence output")
            code, out, err = self.call(["shell", "-T", "-e", "none", "-n",
                                        "test ! -d /proc/%d" % p], timeout, cleanup)
            if code == 0 and not out and not err:
                return None
            raise ProbeError("cannot inspect remote process identity") from error
        if info["start"] != who.start:
            return None  # original identity gone; never signal the reused PID.
        uid_line = next((line for line in status.splitlines() if line.startswith(b"Uid:")), b"")
        require(uid_line and all(int(v) == 2000 for v in uid_line.split()[1:]),
                "remote process does not have shell UID 2000")
        info["uids"] = [int(v) for v in uid_line.split()[1:]]
        info["argv"] = [part.decode("utf-8", "strict") for part in command.split(b"\0") if part]
        return info

    def signal(self, who: RemoteId, number: int, timeout: float) -> None:
        # Check start time and UID inside the same control shell immediately
        # before kill. This is cooperating-process identity, not a pidfd claim.
        script = r'''
p=%d; expected=%d
[ -d "/proc/$p" ] || exit 0
IFS= read -r line < "/proc/$p/stat" || exit 45
rest=${line##*) }; set -- $rest; [ "$#" -ge 20 ] || exit 45
shift 19; [ "$1" = "$expected" ] || exit 0
uid=
while IFS= read -r line; do
  case "$line" in
    Uid:*) uid=${line#Uid:}; break ;;
  esac
done < "/proc/$p/status"
set -- $uid
[ "$#" = 4 ] || exit 45
for value in "$@"; do [ "$value" = 2000 ] || exit 45; done
kill -%d "$p"
''' % (who.pid, who.start, number)
        self.shell(script, timeout, True)

    def owned(self, root: str, timeout: float = 3.0) -> list[RemoteId]:
        # Limited to same-UID processes whose cwd is the owned staging tree.
        # The actual renderer has no external process spawning. This is an extra
        # leak detector, not a hostile/general-purpose process-tree sandbox.
        script = r'''
cd / || exit 45
root=%s
for d in /proc/[0-9]*; do
  [ -r "$d/status" ] || continue
  uid=
  while read -r key a b c e extra; do
    if [ "$key" = 'Uid:' ]; then uid=$a; break; fi
  done < "$d/status" 2>/dev/null
  [ "$uid" = 2000 ] || continue
  cwd=$(readlink "$d/cwd" 2>/dev/null) || continue
  case "$cwd" in "$root"|"$root/"*) ;; *) continue ;; esac
  stat=
  IFS= read -r stat < "$d/stat" 2>/dev/null || continue
  rest=${stat##*) }; set -- $rest; [ "$#" -ge 20 ] || exit 45
  shift 19
  printf '%%s %%s\n' "${d##*/}" "$1"
done
''' % shlex.quote(root)
        raw = self.shell(script, timeout, True)
        return [RemoteId(*map(int, line.split())) for line in raw.splitlines() if line]


def id_marker(raw: bytes) -> RemoteId | None:
    if not raw:
        return None
    fields = raw.split()
    require(len(fields) == 2 and all(f.isdigit() for f in fields), "invalid PID/start marker")
    who = RemoteId(int(fields[0]), int(fields[1]))
    require(who.pid > 1 and who.start > 0, "unusable PID/start marker")
    return who


class RemoteCase:
    def __init__(self, adb: Adb, root: str, case: str, directory: Path):
        require(SAFE_ID.fullmatch(case) is not None, "unsafe remote case id")
        directory.mkdir()
        self.adb, self.root, self.case, self.directory = adb, root, case, directory
        self.parent: RemoteId | None = None
        self.child: RemoteId | None = None
        self.observed_vm = False
        self.completed_before_live_sample = False
        self.out_file = (directory / "stdout.bin").open("xb")
        self.err_file = (directory / "stderr.bin").open("xb")
        command = "exec /system/bin/sh %s %s %s" % (
            shlex.quote(root + "/supervise_backend.sh"), shlex.quote(root), case)
        try:
            self.pipes = Pipes(adb.prefix + ["shell", "-T", "-e", "none", command],
                               Capture(self.out_file, MAX_OUTPUT), Capture(self.err_file, MAX_ERROR))
        except BaseException:
            self.out_file.close()
            self.err_file.close()
            raise
        self.cleanup_result: dict = {}

    def marker_wait(self, name: str, deadline: float) -> RemoteId:
        while time.monotonic() < deadline:
            cancelled()
            self.pipes.step(0)
            require(self.pipes.problem is None, self.pipes.problem or "startup pipe error")
            raw = self.adb.marker(self.root, self.case, name,
                                  timeout=min(2.0, max(0.1, deadline - time.monotonic())))
            if raw:
                if name == "child" and len(raw.split()) == 2 and raw.split()[1] == b"0":
                    # A healthy backend waits for the request that we send only
                    # after startup. Early exit is a gate failure, not a valid
                    # live identity. cleanup() retains wait/exit and stderr.
                    raise ProbeError("VM exited before its startup identity was sampled; inspect wait record and stderr")
                return id_marker(raw)  # type: ignore[return-value]
            require(self.pipes.p.poll() is None, "backend supervisor exited during startup")
            self.pipes.step(0.05)
        raise ProbeError("remote %s startup marker deadline" % name)

    def start(self, deadline: float) -> None:
        startup = min(deadline, self.pipes.started + 10.0)
        self.parent = self.marker_wait("parent", startup)
        parent = self.adb.process(self.parent)
        require(parent is not None, "remote supervisor disappeared")
        argv = parent["argv"]
        require(self.root + "/supervise_backend.sh" in argv and argv[-1] == self.case,
                "unexpected supervisor command line")
        self.adb.shell(": > " + shlex.quote(self.root + "/control/" + self.case + ".go"))
        child = self.marker_wait("child", startup)
        self.child = child
        while time.monotonic() < startup:
            cancelled()
            live = self.adb.process(self.child)
            if live is None:
                # No request is sent until start() returns. A completed child
                # therefore proves early exit, not a successful short render.
                terminal = self.adb.marker(self.root, self.case, "exit", timeout=1.0)
                if terminal:
                    fields = terminal.split()
                    require(len(fields) == 4 and fields[-1] == b"waited"
                            and [int(fields[0]), int(fields[1])] == [self.child.pid, self.child.start],
                            "completed VM identity lacks supervisor wait evidence")
                    self.completed_before_live_sample = True
                    raise ProbeError("VM exited before request was sent (wait exit=%r)" % fields[2][:32])
                self.pipes.step(0.05)
                require(self.pipes.p.poll() is None, "backend exited before launch identity was recorded")
                continue
            if live["argv"] == [self.root + "/dartvm", self.root + "/backend.dill"]:
                require(live["ppid"] == self.parent.pid, "VM has wrong supervisor parent")
                self.observed_vm = True
                write_json(self.directory / "live-process.json", {"supervisor": parent, "vm": live})
                return
            require(live["argv"] == parent["argv"] or self.root + "/supervise_backend.sh" in live["argv"],
                    "unexpected process before VM exec")
            self.pipes.step(0.05)
        raise ProbeError("actual VM launch identity was not observed")

    def cleanup(self, terminate: bool) -> dict:
        """Wait records + pipe EOF + identity disappearance, within ten seconds.

        Terminate only recorded shell-owned identities. A failed confirmation
        always fails the case; killing ADB or the emulator is not a remote pass.
        """
        deadline = time.monotonic() + 10.0
        result: dict = {"confirmed": False, "terminateRequested": terminate,
                        "localForced": False, "extraProcessesObserved": False}
        self.pipes.stop_writing()
        try:
            def remaining() -> float:
                left = deadline - time.monotonic()
                require(left > 0, "remote cleanup budget expired")
                return min(2.0, left)

            if terminate:
                self.adb.shell(": > " + shlex.quote(self.root + "/control/" + self.case + ".abort"),
                               remaining(), True)
                if self.parent is None:
                    self.parent = id_marker(self.adb.marker(self.root, self.case, "parent", True, remaining()))
                if self.child is None:
                    raw = self.adb.marker(self.root, self.case, "child", True, remaining())
                    if raw and raw.split()[-1] != b"0":
                        self.child = id_marker(raw)
                if self.child and self.adb.process(self.child, True, remaining()) is not None:
                    self.adb.signal(self.child, 15, remaining())
                grace = min(deadline, time.monotonic() + 2.0)
                while not self.pipes.done and time.monotonic() < grace:
                    self.pipes.step(0.05)
                if self.child and self.adb.process(self.child, True, remaining()) is not None:
                    self.adb.signal(self.child, 9, remaining())

                self.pipes.close_input()

            while not self.pipes.done and time.monotonic() < deadline:
                self.pipes.step(0.05)
            require(self.pipes.done, "ADB exit and both output EOFs not confirmed")
            self.pipes.close_input()
            result["adbExitCode"] = self.pipes.p.wait(timeout=remaining())
            result["bothOutputPipesEof"] = not self.pipes.readers
            terminal = self.adb.marker(self.root, self.case, "exit", True, remaining())
            result["waitRecord"] = terminal.decode("ascii", "strict")
            if self.child is not None:
                fields = terminal.split()
                require(len(fields) == 4 and fields[-1] == b"waited", "missing remote wait record")
                require([int(fields[0]), int(fields[1])] == [self.child.pid, self.child.start],
                        "remote wait record refers to another VM")
                require(int(fields[2]) == result["adbExitCode"], "shell-v2 exit disagrees with remote wait")
                require(self.adb.process(self.child, True, remaining()) is None,
                        "VM identity still exists, including zombie state")
            else:
                # Startup abort is cleanup only. It never passes an execution case.
                require(terminate and result["adbExitCode"] != 0, "no child execution identity")
            if self.parent:
                require(self.adb.process(self.parent, True, remaining()) is None,
                        "supervisor identity remains after ADB exit")
            leaks = self.adb.owned(self.root, remaining())
            if leaks:
                result["extraProcessesObserved"] = True
                result["extraIdentities"] = [vars(who) for who in leaks]
                for who in leaks:
                    self.adb.signal(who, 9, remaining())
                raise ProbeError("unexpected descendants/owned processes; one-VM assumption failed")
            result["confirmed"] = True
        except BaseException as error:
            result["error"] = str(error)
        finally:
            if not self.pipes.done:
                result["localForced"] = True
                try:
                    self.pipes.force_local_reap()
                except BaseException as error:
                    result["hostReapError"] = str(error)
            else:
                self.pipes.dispose()
            self.out_file.close()
            self.err_file.close()
            self.cleanup_result = result
            write_json(self.directory / "cleanup.json", result)
        return result

    def execute(self, request: bytes, cancel_control: bool = False) -> dict:
        require(len(request) <= MAX_REQUEST, "oversized fixture request")
        deadline = self.pipes.started + 45.0
        successful_io = False
        error: str | None = None
        failure_observation: dict | None = None
        try:
            self.start(deadline)
            self.pipes.send(request, close=not cancel_control)
            if cancel_control:
                while self.pipes.pending:
                    cancelled()
                    require(time.monotonic() < deadline, "cancellation-control send timed out")
                    require(self.pipes.problem is None, self.pipes.problem or "pipe failure")
                    self.pipes.step()
                silence_until = min(deadline, time.monotonic() + 5.0)
                while time.monotonic() < silence_until:
                    cancelled()
                    self.pipes.step(0.05)
                    require(self.pipes.p.poll() is None, "backend exited without mandatory EOF")
                    require(self.pipes.out.count == 0 and self.pipes.err.count == 0,
                            "backend emitted output before EOF")
                require(silence_until < deadline, "insufficient EOF-wait observation budget")
            else:
                while not self.pipes.done:
                    cancelled()
                    require(time.monotonic() < deadline, "Android backend case deadline expired")
                    require(self.pipes.problem is None, self.pipes.problem or "binary pipe failure")
                    self.pipes.step()
                require(self.pipes.problem is None, self.pipes.problem or "binary pipe failure")
                require(self.pipes.p.returncode == 0, "Android VM or launcher exited nonzero")
                require(self.pipes.err.count == 0, "Android VM/launcher emitted stderr")
            successful_io = True
        except BaseException as failure:
            error = str(failure)
            failure_observation = {"localAdbPollReturnCode": self.pipes.p.poll(),
                                   "stdoutBytesObserved": self.pipes.out.count,
                                   "stderrBytesObserved": self.pipes.err.count}
        finally:
            cleanup = self.cleanup(cancel_control or not successful_io)
        result = {"id": self.case, "observedShellUidVm": self.observed_vm,
                  "liveVmProcObserved": self.observed_vm and not self.completed_before_live_sample,
                  "completedBeforeLiveProcSample": self.completed_before_live_sample,
                  "requestBytes": len(request), "requestSha256": hashlib.sha256(request).hexdigest(),
                  "stdout": identity(self.directory / "stdout.bin", False),
                  "stderr": identity(self.directory / "stderr.bin", False), "cleanup": cleanup,
                  "cancelControl": cancel_control, "error": error}
        if failure_observation is not None:
            result["failureObservation"] = failure_observation
        write_json(self.directory / "result.json", result)
        if not (successful_io and self.observed_vm and cleanup["confirmed"]) \
                or (cancel_control and cleanup.get("adbExitCode") == 0):
            # This probe runs only the fixed repository corpus, never user input.
            # Log closed captures, not request bytes; retain the original binaries.
            diagnostic = {"kind": "note-android-case-failure", "id": self.case,
                          "cancelControl": cancel_control, "error": error,
                          "failureObservation": failure_observation,
                          "completedBeforeLiveProcSample": self.completed_before_live_sample,
                          "cleanup": cleanup}
            for name in ("stdout", "stderr"):
                record = result[name]
                with Path(record["path"]).open("rb") as stream:
                    stream.seek(max(0, record["bytes"] - 4096))
                    tail = stream.read(4096)
                diagnostic[name] = {**record, "tailBytes": len(tail),
                                    "tailUtf8": tail.decode("utf-8", "replace")}
            print(json.dumps(diagnostic, sort_keys=True, separators=(",", ":")), flush=True)
        require(successful_io and self.observed_vm and cleanup["confirmed"],
                error or cleanup.get("error", "Android execution/cleanup did not pass"))
        if cancel_control:
            require(cleanup["adbExitCode"] != 0, "cancelled VM unexpectedly returned success")
        return result


def host_dart_string(value: str) -> str:
    return json.dumps(value, ensure_ascii=True).replace("$", r"\$")


def checked_host_call(argv: list[str], out: Path, label: str, cwd: Path) -> None:
    code, stdout, stderr = small(argv, timeout=120.0, cwd=cwd, limit=1024 * 1024)
    (out / (label + ".stdout.log")).write_bytes(stdout)
    (out / (label + ".stderr.log")).write_bytes(stderr)
    require(code == 0 and not stderr, "host corpus bridge failed: %s" % label)


def load_subjects(note: Path, evidence: Path, dart_override: Path | None,
                  host_override: Path | None) -> dict:
    """No downloads/fallbacks: require the current job's exact source products."""
    stage = load_json(evidence / "stage/provenance-x86_64.json")
    elf = load_json(evidence / "elf-x86_64.json")
    kernel = load_json(evidence / "renderer-kernel-x86_64.json")
    source = load_json(evidence / "source-identity.json")
    checkout = load_json(evidence / "note-checkout.json")
    host = load_json(evidence / "renderer-host-inputs.json")
    for name, doc in (("stage", stage), ("ELF", elf), ("Kernel", kernel), ("source", source)):
        require(doc["dartRef"] == DART_REF, "%s Dart source pin mismatch" % name)
    require(stage["contractRef"] == CONTRACT_REF and source["nextContractRef"] == CONTRACT_REF,
            "contract source pin mismatch")
    require(source["flutterRef"] == FLUTTER_REF and host["frameworkRevision"] == FLUTTER_REF,
            "Flutter source pin mismatch")
    require(stage["abi"] == elf["abi"] == kernel["abi"] == "x86_64", "non-x86_64 evidence")
    require(stage["status"] == "feasibility-evidence", "stage is not feasibility-only evidence")
    require(stage["runtimeAcceptance"] is False and stage["consumerParity"] is False,
            "stage report makes an out-of-scope acceptance claim")
    require(stage["workflowRun"] == os.environ["GITHUB_RUN_ID"], "stage belongs to another run")
    for key, env in (("workflowRunId", "GITHUB_RUN_ID"), ("workflowRunAttempt", "GITHUB_RUN_ATTEMPT"),
                     ("workflowJob", "GITHUB_JOB")):
        require(all(doc[key] == os.environ[env] for doc in (checkout, kernel, source, elf)),
                "source products belong to another run/attempt/job")
    require(stage["workflowRunAttempt"] == os.environ["GITHUB_RUN_ATTEMPT"]
            and stage["workflowJob"] == os.environ["GITHUB_JOB"], "stage belongs to another attempt/job")
    require(checkout["noteCheckoutRef"] == source["noteCheckoutRef"] == kernel["noteCheckoutRef"]
            == stage["noteCheckoutRef"] == elf["noteCheckoutRef"],
            "Note source identity disagrees")
    require(re.fullmatch(r"[0-9a-f]{40}", source["noteCheckoutRef"]) is not None,
            "Note checkout identity unavailable")
    require(checkout["githubSha"] == os.environ["GITHUB_SHA"], "workflow event identity changed")
    require(stage["rendererCompilationEvidence"] == "renderer-kernel-x86_64.json", "wrong Kernel report")
    runtimes = [v for v in elf["artifacts"] if v["label"] == "//runtime/bin:dartvm"]
    require(len(runtimes) == 1, "need exactly the source-built dartvm GN output")
    vm = runtimes[0]
    require(vm["machineId"] == 0x3e and vm["type"] == "ET_DYN" and vm["entry"] != 0
            and vm["interpreter"] == "/system/bin/linker64", "subject is not an Android x64 PIE")
    require(vm["loads"] and all(v["meetsMinimum"] and v["offsetCongruent"] for v in vm["loads"]),
            "runtime lacks recorded 16 KiB ELF alignment")
    runtime_rows = [v for v in stage["files"] if v["kind"] == "android-runtime"
                    and v["abi"] == "x86_64" and v["sourceOutput"] == vm["output"]]
    kernels = [v for v in stage["files"] if v["kind"] == "renderer-kernel"
               and v["role"] == "application-jit-kernel" and v["abi"] == "x86_64"]
    require(len(runtime_rows) == len(kernels) == 1, "ambiguous runtime/Kernel inventory")
    runtime_row, kernel_row = runtime_rows[0], kernels[0]
    runtime_path = confined(evidence, runtime_row["stagedPath"])
    kernel_path = confined(evidence, kernel_row["stagedPath"])
    require(runtime_path.name == "dartvm" and kernel_path.name == "backend.dill", "unexpected subject filenames")
    runtime_id = verify_file(runtime_path, runtime_row)
    require(runtime_id["sha256"] == vm["sha256"] and runtime_id["bytes"] == vm["bytes"],
            "staged runtime differs from ELF report")
    with runtime_path.open("rb") as stream:
        header = stream.read(64)
    require(len(header) == 64 and header[:6] == b"\x7fELF\x02\x01"
            and struct.unpack_from("<H", header, 18)[0] == 0x3e
            and struct.unpack_from("<H", header, 16)[0] == 3, "runtime header mismatch")
    kernel_id = verify_file(kernel_path, kernel_row)
    require(kernel_id["sha256"] == kernel["output"]["sha256"]
            and kernel_id["bytes"] == kernel["output"]["bytes"], "staged Kernel differs from compilation output")
    require(kernel_row["sourceOutput"] == "generated/x86_64/backend.dill", "wrong generated Kernel path")
    command = kernel["command"]
    require("--aot" not in command and "--target=vm" in command and "--link-platform" in command,
            "expected linked JIT Kernel compilation command")
    require(Path(command[-1]) == note / "tool/renderer/bin/render_snapshot.dart", "different renderer entrypoint")
    require(host["archiveRevision"] == DART_REF and host["dartSdkVersion"] == "3.14.0", "wrong host SDK")
    host_dart = Path(host["hostDart"]["path"]).resolve()
    inferred_host_sdk = host_dart.parents[1]
    compiler_inputs = kernel["inputs"]
    source_compiler = Path(compiler_inputs["sourceCompiler"]["path"]).resolve()
    inferred_dart_root = source_compiler.parents[3]
    if host_override is not None:
        require(host_override.resolve() == inferred_host_sdk, "--host-sdk differs from recorded host SDK")
    if dart_override is not None:
        require(dart_override.resolve() == inferred_dart_root, "--dart-root differs from recorded source checkout")
    require(source_compiler == inferred_dart_root / "pkg/vm/bin/gen_kernel.dart", "cannot infer source SDK root")
    require(Path(compiler_inputs["compilerPackageConfig"]["path"]).resolve()
            == inferred_dart_root / ".dart_tool/package_config.json",
            "source compiler package config does not belong to pinned checkout")
    require(Path(compiler_inputs["platformKernel"]["path"]).resolve()
            == inferred_dart_root / "out/ProductAndroidX64/vm_platform.dill",
            "Kernel was not compiled against the x86_64 GN platform input")
    for record in compiler_inputs.values():
        verify_file(Path(record["path"]), record)
    verify_file(Path(kernel["depfile"]["path"]), kernel["depfile"])
    host_records = [host["hostDart"], host["archiveRevisionMarker"], *host["hostSnapshots"]]
    if host["hostDartVm"] is not None:
        host_records.append(host["hostDartVm"])
    for record in host_records:
        verify_file(Path(record["path"]), record)
    source_records = {name: verify_file(note / name, record)
                      for name, record in host["rendererInputs"].items()}
    for relative in ("tool/renderer/test/corpus.dart", "tool/renderer/test/backend_process_check.dart",
                     "tool/renderer/test/process_runner.dart"):
        source_records[relative] = identity(note / relative)
    config = note / "tool/renderer/.dart_tool/package_config.json"
    verify_file(config, host["rendererPackageConfig"])
    require(host["rendererPackageConfig"] == compiler_inputs["rendererPackageConfig"],
            "reference package config differs from Kernel compile")
    return {"runtime": runtime_id, "kernel": kernel_id, "hostDart": str(host_dart),
            "dartRoot": str(inferred_dart_root), "hostSdk": str(inferred_host_sdk),
            "packageConfig": str(config), "sourceInputs": source_records,
            "hostInputs": host_records, "compilerInputs": list(compiler_inputs.values()),
            "compilerDepfile": kernel["depfile"], "source": source, "checkout": checkout,
            "dynamicNeeded": vm["dynamic"]["needed"],
            "reports": {name: identity(evidence / name) for name in (
                "stage/provenance-x86_64.json", "elf-x86_64.json", "renderer-kernel-x86_64.json",
                "renderer-host-inputs.json", "source-identity.json", "note-checkout.json")}}


def generate_reference(note: Path, out: Path, inputs: dict) -> list[dict]:
    bridge = DART_BRIDGE
    for token, relative in (("@@CORPUS@@", "tool/renderer/test/corpus.dart"),
                            ("@@CHECKER@@", "tool/renderer/test/backend_process_check.dart"),
                            ("@@RENDERER@@", "lib/markdown/md_snapshot_renderer.dart")):
        bridge = bridge.replace(token, host_dart_string((note / relative).as_uri()))
    source = out / "host_corpus_bridge.dart"
    source.write_text(bridge, encoding="utf-8")
    argv = [inputs["hostDart"], "--packages=" + inputs["packageConfig"], str(source), "export", str(out)]
    checked_host_call(argv, out, "host-export", note / "tool/renderer")
    manifest = load_json(out / "fixture-manifest.json")
    require(manifest.get("schemaVersion") == 1 and manifest.get("mode") == "export",
            "invalid Dart fixture manifest")
    rows = manifest.get("cases")
    require(isinstance(rows, list), "Dart fixture manifest cases must be a list")
    host_export = load_json(out / "host-export.json")
    require(host_export == manifest, "Dart fixture manifest and host export differ")
    require(isinstance(rows, list) and len(rows) <= 64, "invalid corpus manifest")
    ids = [row["id"] for row in rows]
    require(len(ids) == len(set(ids)) and REQUIRED_CASES.issubset(ids), "missing/duplicate required corpus cases")
    for row in rows:
        require(SAFE_ID.fullmatch(row["id"]) is not None and row["id"] != "CANCEL", "unsafe corpus id")
        for kind, maximum in (("request", MAX_REQUEST), ("expected", MAX_OUTPUT)):
            path = out / "fixtures" / (row["id"] + "." + kind + ".bin")
            data = read_bytes(path, maximum)
            require(len(data) == row[kind + "Bytes"], "host fixture length mismatch")
            row[kind] = identity(path)
    write_json(out / "fixture-identities.json", {"cases": rows, "bridge": identity(source)})
    return rows


def image_tuple(image_package: str, expected_api: int, expected_page_size: int) -> tuple[int, str, int]:
    parts = image_package.split(";")
    require(len(parts) == 4 and parts[0] == "system-images" and parts[1].startswith("android-"),
            "image package must be a complete sdkmanager system-image ID")
    try:
        api = int(parts[1].removeprefix("android-"))
    except ValueError as error:
        raise ProbeError("image package API is not numeric") from error
    target, abi = parts[2], parts[3]
    require(abi == "x86_64" and api == expected_api,
            "image package/API does not match expected x86_64 API")
    allowed = {(29, "google_apis", 4096), (35, "google_apis_ps16k", 16384)}
    require((api, target, expected_page_size) in allowed,
            "unsupported reviewed Android image/page-size tuple")
    return api, target, expected_page_size


def prepare_device(adb: Adb, sdk: Path, image_package: str,
                   expected_api: int, expected_page_size: int, out: Path) -> dict:
    api, target, page = image_tuple(image_package, expected_api, expected_page_size)
    code, devices, err = small([adb.prefix[0], "devices", "-l"])
    require(code == 0 and not err, "cannot enumerate ADB transports")
    online = [line.split()[0] for line in devices.decode("ascii").splitlines()[1:]
              if len(line.split()) >= 2 and line.split()[1] == "device"]
    require(online == [adb.serial], "one dedicated online emulator is required")
    code, features, err = adb.call(["features"])
    # The CLI prints one feature per line, not the wire protocol's CSV list.
    feature_names = features.decode("ascii").splitlines()
    print("ADB negotiated features: %r (exit %d)" % (feature_names, code), flush=True)
    require(code == 0 and not err and "shell_v2" in feature_names,
            "shell protocol v2 with remote exit status is required")
    values = {key: adb.text(command) for key, command in {
        "api": "getprop ro.build.version.sdk", "abi": "getprop ro.product.cpu.abi",
        "machine": "uname -m", "pageSize": "getconf PAGE_SIZE", "uid": "id -u",
        "bootCompleted": "getprop sys.boot_completed", "fingerprint": "getprop ro.build.fingerprint",
        "bootId": "cat /proc/sys/kernel/random/boot_id", "selinux": "getenforce",
    }.items()}
    require(values["api"] == str(api) and values["abi"] == values["machine"] == "x86_64",
            "wrong Android API or ABI")
    require(values["pageSize"] == str(page), "observed page size differs from selected profile")
    require(values["uid"] == "2000" and values["bootCompleted"] == "1", "not a booted shell-UID emulator")
    image_root = sdk / "system-images" / ("android-%d" % api) / target / "x86_64"
    props_path = image_root / "source.properties"
    props = props_path.read_text(encoding="utf-8")
    properties = dict(line.split("=", 1) for line in props.splitlines() if "=" in line and not line.startswith("#"))
    properties = {key.strip(): value.strip() for key, value in properties.items()}
    require(properties.get("AndroidVersion.ApiLevel") == str(api)
            and properties.get("SystemImage.Abi") == "x86_64"
            and properties.get("Pkg.Revision"),
            "installed image properties disagree with selected image")
    # The SDK package directory is not a tag: google_apis_ps16k is published
    # with page_size_16kb and google_apis tags. Check the installed package ID
    # and typed metadata instead of guessing source.properties tag encoding.
    package_path = image_root / "package.xml"
    package_bytes = read_bytes(package_path, 1024 * 1024)
    package_xml = ET.fromstring(package_bytes)
    def local_name(element: ET.Element) -> str:
        return element.tag.rsplit("}", 1)[-1]

    packages = [element for element in package_xml.iter() if local_name(element) == "localPackage"]
    require(len(packages) == 1 and packages[0].get("path") == image_package,
            "installed package.xml identity differs from selected image")
    details = [element for element in packages[0] if local_name(element) == "type-details"]
    require(len(details) == 1, "installed image lacks unambiguous typed metadata")
    api_nodes = [element.text for element in details[0] if local_name(element) == "api-level"]
    abi_nodes = [element.text for element in details[0] if local_name(element) == "abi"]
    tags = [node.text for tag in details[0] if local_name(tag) == "tag"
            for node in tag if local_name(node) == "id"]
    required_tag = "page_size_16kb" if target == "google_apis_ps16k" else "google_apis"
    allowed_tags = {required_tag, "google_apis"}
    require(api_nodes == [str(api)] and abi_nodes == ["x86_64"]
            and len(tags) == len(set(tags)) and required_tag in tags
            and set(tags).issubset(allowed_tags),
            "installed package.xml API/ABI/tags disagree with selected image")
    (out / "image-source.properties").write_text(props, encoding="utf-8")
    (out / "image-package.xml").write_bytes(package_bytes)
    code, version, err = small([adb.prefix[0], "version"])
    require(code == 0 and not err, "cannot record ADB version")
    # AOSP qemu ae9d18d2b6261179fbd57fffec720a04f7bfb053:
    # android/emulator/main-emulator.cpp:587-589,656-658,1123-1125,1300-1313
    # supports version queries on the headless executable without Qt setup.
    emulator_command = [str(sdk / "emulator/emulator"), "-no-window", "-version"]
    code, emulator, stderr = small(emulator_command, timeout=10)
    stdout_path, stderr_path = out / "emulator-version.stdout.log", out / "emulator-version.stderr.log"
    stdout_path.write_bytes(emulator)
    stderr_path.write_bytes(stderr)
    version_probe = {"command": emulator_command, "exitCode": code,
                     "stdout": identity(stdout_path, False), "stderr": identity(stderr_path, False),
                     "stdoutTail": emulator[-4096:].decode("utf-8", "replace"),
                     "stderrTail": stderr[-4096:].decode("utf-8", "replace")}
    write_json(out / "emulator-version.json", version_probe)
    print(json.dumps({"kind": "note-emulator-version", **version_probe}, sort_keys=True), flush=True)
    require(code == 0, "cannot record emulator version (exit %d; see emulator-version.json)" % code)
    return {**values, "serial": adb.serial,
            "imagePackage": "system-images;android-%d;%s;x86_64" % (api, target),
            "imageSourceProperties": identity(props_path), "imageRevision": properties["Pkg.Revision"],
            "imagePackageXml": identity(package_path), "imageTags": tags,
            "adbVersion": version.decode("utf-8", "replace"),
            "emulatorVersion": (emulator + stderr).decode("utf-8", "replace"),
            "actionRef": EMULATOR_ACTION_REF,
            "actionRefClaim": "workflow pin supplied by Main; not authenticated by an ADB process"}


def calibrate_transport(adb: Adb) -> None:
    # No PTY, no -x, no echo, no local shell, no text conversion.
    data = bytes(range(256)) + b"\x00\r\n\xff~.\n"
    out, err = io.BytesIO(), io.BytesIO()
    proc = Pipes(adb.prefix + ["shell", "-T", "-e", "none", "exec /system/bin/cat"],
                 Capture(out, 4096), Capture(err, 4096))
    proc.send(data)
    try:
        while not proc.done:
            cancelled()
            require(time.monotonic() - proc.started < 5, "binary transport calibration timed out")
            require(proc.problem is None, proc.problem or "transport calibration failed")
            proc.step()
        require(proc.p.returncode == 0 and out.getvalue() == data and not err.getvalue(),
                "ADB raw binary transport/EOF/exit calibration failed")
    finally:
        if not proc.done:
            proc.force_local_reap()
        else:
            proc.dispose()
    # A successful cat only proves exit zero; require a real nonzero status too.
    code, stdout, stderr = adb.call(["shell", "-T", "-e", "none", "-n", "exit 37"])
    require(code == 37 and not stdout and not stderr,
            "ADB shell-v2 remote nonzero exit status calibration failed")


def push_subjects(adb: Adb, root: str, inputs: dict, rows: list[dict], out: Path) -> None:
    qroot = shlex.quote(root)
    adb.shell("[ ! -e {r} ] && umask 077 && mkdir {r} && mkdir {r}/control {r}/home {r}/tmp".format(r=qroot))
    supervisor = out / "supervise_backend.sh"
    supervisor.write_text(REMOTE_SUPERVISOR.replace("@@IDS@@", "|".join(row["id"] for row in rows)),
                          encoding="utf-8", newline="\n")
    members = {"dartvm": Path(inputs["runtime"]["path"]),
               "backend.dill": Path(inputs["kernel"]["path"]), "supervise_backend.sh": supervisor}
    for name, path in members.items():
        code, stdout, err = adb.call(["push", str(path), root + "/" + name], timeout=60)
        (out / (name + ".push.log")).write_bytes(stdout + err)
        require(code == 0, "ADB push failed for %s" % name)
        text = adb.text("sha256sum " + shlex.quote(root + "/" + name))
        require(text.split()[0] == sha(path), "device file hash mismatch: %s" % name)
    adb.shell("chmod 700 %s/dartvm %s/supervise_backend.sh" % (qroot, qroot))
    write_json(out / "device-members.json", {name: identity(path) for name, path in members.items()})


def compare_files(left: Path, right: Path) -> bool:
    if left.stat().st_size != right.stat().st_size:
        return False
    with left.open("rb") as a, right.open("rb") as b:
        while True:
            x, y = a.read(CHUNK), b.read(CHUNK)
            if x != y:
                return False
            if not x:
                return True


def verify_inputs_unchanged(note: Path, runtime: Path, inputs: dict) -> None:
    for name, record in inputs["sourceInputs"].items():
        verify_file(note / name, record)
    for record in (inputs["runtime"], inputs["kernel"], *inputs["hostInputs"],
                   *inputs["compilerInputs"], inputs["compilerDepfile"]):
        verify_file(Path(record["path"]), record)
    for name, record in inputs["reports"].items():
        verify_file(runtime / name, record)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--evidence", type=Path, required=True,
                        help="Absolute same-job runtime-probe evidence directory")
    parser.add_argument("--expected-api", type=int, choices=(29, 35), required=True)
    parser.add_argument("--expected-page-size", type=int, choices=(4096, 16384), required=True)
    parser.add_argument("--image-package", required=True,
                        help="Exact SDK ID, e.g. system-images;android-35;google_apis_ps16k;x86_64")
    parser.add_argument("--note-root", type=Path, default=Path.cwd())
    parser.add_argument("--dart-root", type=Path)
    parser.add_argument("--host-sdk", type=Path)
    parser.add_argument("--android-sdk", type=Path)
    parser.add_argument("--serial")
    parser.add_argument("--adb", default="adb")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    # This check precedes all output creation and subprocess work.
    require(os.environ.get("GITHUB_ACTIONS") == "true"
            and os.environ.get("RUNNER_ENVIRONMENT") == "github-hosted"
            and sys.platform.startswith("linux"), "GitHub-hosted Linux execution only")
    for key in ("GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT", "GITHUB_JOB", "GITHUB_SHA"):
        require(bool(os.environ.get(key)), "missing hosted identity: %s" % key)
    for key in ("GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT"):
        require(os.environ[key].isdigit(), "non-numeric hosted identity")
    note, evidence = args.note_root.resolve(), args.evidence.resolve()
    sdk_value = args.android_sdk or Path(os.environ.get("ANDROID_SDK_ROOT") or os.environ.get("ANDROID_HOME", ""))
    require(str(sdk_value) not in ("", "."), "--android-sdk or ANDROID_SDK_ROOT is required")
    sdk = sdk_value.resolve()
    require(evidence.is_absolute() and evidence.is_dir(), "--evidence must be an existing absolute same-job path")
    image_api, image_target, _ = image_tuple(args.image_package, args.expected_api, args.expected_page_size)
    slug = "api%d-%s-x86_64" % (image_api, image_target)
    out = evidence / ("android-shell-" + slug)
    require(not out.exists(), "refusing an existing process-proof evidence directory")
    out.mkdir()
    report: dict = {"schemaVersion": 1, "startedAt": utc(), "status": "failed",
                    "profile": slug, "imagePackage": args.image_package,
                    "dartRef": DART_REF, "flutterRef": FLUTTER_REF,
                    "contractRef": CONTRACT_REF, "emulatorActionRef": EMULATOR_ACTION_REF,
                    "workflowRunId": os.environ["GITHUB_RUN_ID"],
                    "workflowRunAttempt": os.environ["GITHUB_RUN_ATTEMPT"], "workflowJob": os.environ["GITHUB_JOB"],
                    "androidShellExecution": {"status": "not-started", "uid": 2000, "abi": "x86_64"},
                    "runtimeAcceptance": False, "productAcceptance": False, "releaseAcceptance": False,
                    "consumerParity": False, "nextUidAcceptance": False, "arm64Execution": False,
                    "cases": []}
    adb: Adb | None = None
    device_root: str | None = None
    cleanup_unconfirmed = False
    try:
        signal.signal(signal.SIGTERM, on_signal)
        signal.signal(signal.SIGINT, on_signal)
        cancelled()
        inputs = load_subjects(note, evidence, args.dart_root, args.host_sdk)
        report["subjects"] = inputs
        report["harness"] = identity(Path(__file__).resolve())
        rows = generate_reference(note, out, inputs)
        adb_binary = shutil.which(args.adb)
        require(adb_binary is not None, "host ADB executable is unavailable")
        if args.serial:
            serial = args.serial
        elif os.environ.get("ANDROID_SERIAL"):
            serial = os.environ["ANDROID_SERIAL"]
        else:
            code, devices, err = small([adb_binary, "devices", "-l"])
            require(code == 0 and not err, "cannot enumerate ADB transports")
            online = [line.split()[0] for line in devices.decode("ascii").splitlines()[1:]
                      if len(line.split()) >= 2 and line.split()[1] == "device"
                      and line.split()[0].startswith("emulator-")]
            require(len(online) == 1, "provide --serial unless exactly one emulator is online")
            serial = online[0]
        adb = Adb(str(adb_binary), serial)
        device = prepare_device(adb, sdk, args.image_package, args.expected_api,
                                args.expected_page_size, out)
        report["device"] = device
        calibrate_transport(adb)
        suffix = os.urandom(8).hex()
        device_root = "/data/local/tmp/qfli-note-%s-%s-%s-%s" % (
            os.environ["GITHUB_RUN_ID"], os.environ["GITHUB_RUN_ATTEMPT"], slug, suffix)
        report["deviceRoot"] = device_root
        push_subjects(adb, device_root, inputs, rows, out)
        (out / "cases").mkdir()
        report["androidShellExecution"]["status"] = "running"
        # Prove that the real backend blocks on mandatory EOF and is reaped when
        # cancelled before relying on the cleanup path for the positive corpus.
        first = next(row for row in rows if row["id"] == "C01")
        control = RemoteCase(adb, device_root, "CANCEL", out / "cases/CANCEL")
        try:
            report["cancellationControl"] = control.execute(read_bytes(Path(first["request"]["path"]), MAX_REQUEST), True)
        finally:
            cleanup_unconfirmed |= not control.cleanup_result.get("confirmed", False)
        for row in rows:
            cancelled()
            subject = RemoteCase(adb, device_root, row["id"], out / "cases" / row["id"])
            try:
                result = subject.execute(read_bytes(Path(row["request"]["path"]), MAX_REQUEST))
            finally:
                cleanup_unconfirmed |= not subject.cleanup_result.get("confirmed", False)
            expected = Path(row["expected"]["path"])
            require(compare_files(Path(result["stdout"]["path"]), expected),
                    "%s: full framed Android response differs from the host reference" % row["id"])
            result["expected"] = row["expected"]
            result["byteExactParity"] = True
            report["cases"].append(result)
            write_json(out / "report.json", report)
        bridge = out / "host_corpus_bridge.dart"
        checked_host_call([inputs["hostDart"], "--packages=" + inputs["packageConfig"],
                           str(bridge), "verify", str(out)], out, "host-verify", note / "tool/renderer")
        verify_inputs_unchanged(note, evidence, inputs)
        require(adb.text("cat /proc/sys/kernel/random/boot_id") == device["bootId"], "emulator rebooted during cases")
        require(not adb.owned(device_root), "owned device processes remain")
        # Sole disposable device tree, after confirmed process and stream cleanup.
        adb.shell("rm -rf -- " + shlex.quote(device_root))
        report["deviceStagingRemovedAfterCleanup"] = True
        report["status"] = "passed"
        report["androidShellExecution"].update(status="passed", casesPassed=len(rows),
                                                pageSize=int(device["pageSize"]), api=int(device["api"]),
                                                cancellationAndReaping=True)
    except BaseException as error:
        report["error"] = {"type": type(error).__name__, "message": str(error)}
        report["androidShellExecution"]["status"] = "failed"
        if cleanup_unconfirmed and adb is not None:
            # Last containment of this dedicated emulator, never cleanup proof.
            try:
                code, stdout, stderr = adb.call(["emu", "kill"], timeout=3, cleanup=True)
                report["emulatorContainment"] = {"attempted": True, "exitCode": code,
                                                  "stdout": stdout.decode("utf-8", "replace"),
                                                  "stderr": stderr.decode("utf-8", "replace")}
            except BaseException as failure:
                report["emulatorContainment"] = {"attempted": True, "error": str(failure)}
        print("Android shell process proof failed: %s" % error, file=sys.stderr)
    finally:
        if device_root is not None and adb is not None and not cleanup_unconfirmed \
                and not report.get("deviceStagingRemovedAfterCleanup"):
            try:
                if not adb.owned(device_root, timeout=3.0):
                    adb.shell("rm -rf -- " + shlex.quote(device_root), timeout=3.0, cleanup=True)
                    report["deviceStagingRemovedAfterCleanup"] = True
                else:
                    cleanup_unconfirmed = True
                    report["deviceStagingCleanupError"] = "owned process remains"
            except BaseException as cleanup_error:
                cleanup_unconfirmed = True
                report["deviceStagingCleanupError"] = str(cleanup_error)
        report["finishedAt"] = utc()
        report["cleanupUnconfirmed"] = cleanup_unconfirmed
        if cleanup_unconfirmed:
            report["status"] = "failed"
            report["androidShellExecution"]["status"] = "failed"
        if adb is not None:
            report["adbControlCommands"] = adb.commands
        write_json(out / "report.json", report)
        subjects = report.get("subjects", {})
        device = report.get("device", {})
        print(json.dumps({
            "kind": "note-android-shell-result",
            "schemaVersion": 1,
            "status": report["status"],
            "noteCheckoutRef": subjects.get("checkout", {}).get("noteCheckoutRef"),
            "githubSha": os.environ["GITHUB_SHA"],
            "workflowRunId": report["workflowRunId"],
            "workflowRunAttempt": report["workflowRunAttempt"],
            "workflowJob": report["workflowJob"],
            "imagePackage": report["imagePackage"],
            "observedApi": device.get("api"),
            "observedPageSize": device.get("pageSize"),
            "observedUid": device.get("uid"),
            "byteExactCases": [row["id"] for row in report["cases"] if row.get("byteExactParity")],
            "cancellationAndReaping": report["androidShellExecution"].get("cancellationAndReaping", False),
            "cleanupUnconfirmed": cleanup_unconfirmed,
            "runtime": subjects.get("runtime"),
            "kernel": subjects.get("kernel"),
            "report": identity(out / "report.json"),
            "runtimeAcceptance": False,
            "nextUidAcceptance": False,
            "productAcceptance": False,
            "consumerParity": False,
            "releaseAcceptance": False,
        }, sort_keys=True))
    return 0 if report["status"] == "passed" and not cleanup_unconfirmed else 1


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (ProbeError, OSError, ValueError, KeyError, TypeError) as error:
        print("FAIL: %s" % error, file=sys.stderr)
        raise SystemExit(1)
