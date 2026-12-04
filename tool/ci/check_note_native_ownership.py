#!/usr/bin/env python3
"""Hosted-only installed Note-UID native ownership gate, not a renderer gate.

Verify the built PIE and debug APK identity chain, install the two supplied APKs,
then run the one fixed instrumentation test. No subject is launched with adb
shell/run-as. Standard library only; all subprocess work is GitHub-hosted only.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import selectors
import shlex
import shutil
import signal
import stat
import struct
import subprocess
import sys
import time
from datetime import datetime, timezone
import zipfile

TARGET = "com.azurekiln.qfli.note"
TEST_PACKAGE = TARGET + ".test"
TEST_CLASS = TARGET + ".NativeOwnershipTest"
TEST_METHOD = "testNativeOwnership"
RUNNER = "android.test.InstrumentationTestRunner"
PROBE_NAME = "libqfli_note_ownership_probe.so"
PROBE_MEMBER = "lib/x86_64/" + PROBE_NAME
SCOPE = "note-uid-native-ownership"
ANDROID_NS = "http://schemas.android.com/apk/res/android"
MAX_PROBE = 16 * 1024 * 1024
MAX_LOG = 2 * 1024 * 1024
MAX_ERROR = 256 * 1024
SHA = re.compile(r"[0-9a-f]{64}\Z")
REF = re.compile(r"[0-9a-f]{40}\Z")
BOOLEAN_FIELDS = {
    "subreaperVerified", "childCensusVerified", "wnowaitVerified",
    "termToKillVerified", "escapedDescendantReaped", "rootExitHeldWriterObserved",
    "nativeStdoutEof", "nativeStderrEof", "noChildren", "success",
}


class Failure(RuntimeError):
    pass


def require(condition: object, message: str) -> None:
    if not condition:
        raise Failure(message)


def hosted_identity() -> dict:
    # This precedes argument processing, output creation and subprocess work.
    require(sys.platform.startswith("linux")
            and os.environ.get("GITHUB_ACTIONS") == "true"
            and os.environ.get("NOTE_RUNNER_ENVIRONMENT") == "github-hosted",
            "Run only on a GitHub-hosted Linux runner.")
    sha = os.environ.get("GITHUB_SHA", "")
    require(REF.fullmatch(sha), "GITHUB_SHA must identify the event revision.")
    identity = {"githubSha": sha}
    for key in ("GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT"):
        value = os.environ.get(key, "")
        require(re.fullmatch(r"[1-9][0-9]*", value), "Missing/invalid " + key)
        identity[key] = value
    require(bool(os.environ.get("GITHUB_JOB")), "Missing GITHUB_JOB")
    identity["GITHUB_JOB"] = os.environ["GITHUB_JOB"]
    identity["eventName"] = os.environ.get("GITHUB_EVENT_NAME", "")
    head = os.environ.get("PR_HEAD_SHA", "")
    if identity["eventName"] == "pull_request":
        require(REF.fullmatch(head), "PR_HEAD_SHA is required for pull-request evidence.")
    elif head:
        require(REF.fullmatch(head), "Invalid PR_HEAD_SHA")
    identity["pullRequestHeadSha"] = head or None
    identity["note"] = "Event SHA and PR head are distinct; source file hashes are retained."
    return identity


def utc() -> str:
    return datetime.now(timezone.utc).isoformat()


def file_identity(path: Path, maximum: int = 1024 * 1024 * 1024) -> dict:
    require(path.is_absolute() and path.is_file() and not path.is_symlink(),
            "Missing/nonregular/linked input: " + str(path))
    before = path.stat()
    require(0 < before.st_size <= maximum, "Empty/oversized input: " + str(path))
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(65536), b""):
            digest.update(block)
    after = path.stat()
    fields = ("st_dev", "st_ino", "st_size", "st_mtime_ns", "st_ctime_ns")
    require(all(getattr(before, key) == getattr(after, key) for key in fields),
            "Input changed while hashing: " + str(path))
    return {"path": str(path), "bytes": after.st_size, "sha256": digest.hexdigest()}


def absolute_input(value: Path) -> Path:
    path = Path(os.path.abspath(value))
    require(not any(part.is_symlink() for part in (path, *path.parents)),
            "Input path has a symlink: " + str(path))
    return path


def write_json(path: Path, value: dict) -> None:
    with path.open("x", encoding="utf-8", newline="\n") as stream:
        stream.write(json.dumps(value, ensure_ascii=True, indent=2, allow_nan=False) + "\n")


class Commands:
    """Finite POSIX command capture. Failure never certifies remote cleanup."""

    def __init__(self, evidence: Path):
        self.evidence = evidence
        self.records: list[dict] = []

    def run(self, argv: list[str], label: str, timeout: float = 15.0) -> tuple[int, bytes, bytes]:
        require(re.fullmatch(r"[a-z0-9-]+", label), "Invalid command label")
        record: dict = {"argv": argv, "timeoutSeconds": timeout, "label": label}
        self.records.append(record)
        captures = {"stdout": bytearray(), "stderr": bytearray()}
        counts = {"stdout": 0, "stderr": 0}
        paths = {name: self.evidence / (label + "." + name + ".log") for name in captures}
        streams = {name: path.open("xb") for name, path in paths.items()}
        process = None
        selector = selectors.DefaultSelector()
        started = time.monotonic()
        problem = None
        try:
            process = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                       stderr=subprocess.PIPE, shell=False, text=False,
                                       bufsize=0, start_new_session=True)
            for name, pipe in (("stdout", process.stdout), ("stderr", process.stderr)):
                require(pipe is not None, "Missing command pipe")
                os.set_blocking(pipe.fileno(), False)
                selector.register(pipe, selectors.EVENT_READ, name)
            deadline = started + timeout
            kill_deadline = None
            while selector.get_map() or process.poll() is None:
                now = time.monotonic()
                if problem is None and now >= deadline:
                    problem = "command deadline exceeded"
                if problem is not None and kill_deadline is None:
                    try:
                        os.killpg(process.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                    kill_deadline = now + 2.0
                if kill_deadline is not None and now >= kill_deadline:
                    break
                for key, _events in selector.select(0.05):
                    try:
                        block = os.read(key.fd, 65536)
                    except BlockingIOError:
                        continue
                    name = key.data
                    if not block:
                        selector.unregister(key.fileobj)
                        key.fileobj.close()
                        continue
                    counts[name] += len(block)
                    limit = MAX_LOG if name == "stdout" else MAX_ERROR
                    remaining = max(0, limit - len(captures[name]))
                    stored = block[:remaining]
                    captures[name].extend(stored)
                    streams[name].write(stored)
                    if counts[name] > limit and problem is None:
                        problem = "command output exceeded capture limit"
            require(process.poll() is not None, "Host command did not exit after containment")
            process.wait(timeout=0.1)
            record["exitCode"] = process.returncode
            if selector.get_map() and problem is None:
                problem = "command pipes did not reach EOF"
            record["captureProblem"] = problem
        except BaseException as error:
            record["error"] = str(error)
            raise
        finally:
            if process is not None and process.poll() is None:
                try:
                    os.killpg(process.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                try:
                    process.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    record["hostReapUnconfirmed"] = True
            for key in list(selector.get_map().values()):
                key.fileobj.close()
            selector.close()
            for stream in streams.values():
                stream.close()
            record["elapsedMs"] = int((time.monotonic() - started) * 1000)
            for name in captures:
                data = bytes(captures[name])
                record[name] = {"path": paths[name].name, "observedBytes": counts[name],
                                "capturedBytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
                                "tailUtf8": data[-4096:].decode("utf-8", "replace")}
            write_json(self.evidence / (label + ".command.json"), record)
        require(problem is None, label + ": " + str(problem))
        return int(process.returncode), bytes(captures["stdout"]), bytes(captures["stderr"])

    def checked(self, argv: list[str], label: str, timeout: float = 15.0,
                quiet_error: bool = True) -> bytes:
        code, out, err = self.run(argv, label, timeout)
        require(code == 0 and (not quiet_error or not err),
                "%s failed (exit %d; see bounded command logs)." % (label, code))
        return out


def elf_evidence(data: bytes) -> dict:
    require(len(data) >= 64 and data[:7] == b"\x7fELF\x02\x01\x01", "Probe is not ELF64 little-endian.")
    e_type, machine, version, entry, phoff = struct.unpack_from("<HHIQQ", data, 16)
    phsize, phcount = struct.unpack_from("<HH", data, 54)
    require(e_type == 3 and machine == 62 and version == 1 and entry > 0,
            "Probe must be a nonzero-entry x86_64 ET_DYN PIE.")
    require(phsize == 56 and 0 < phcount <= 512 and phoff >= 64
            and phoff + phsize * phcount <= len(data), "Invalid ELF program header table.")
    loads, interpreters = [], []
    for index in range(phcount):
        kind, flags, offset, address, _physical, size, memory, alignment = struct.unpack_from(
            "<IIQQQQQQ", data, phoff + index * phsize)
        require(offset + size <= len(data), "ELF segment extends beyond file.")
        if kind == 1:
            require(memory >= size and alignment >= 16384 and alignment & (alignment - 1) == 0
                    and offset % alignment == address % alignment,
                    "Probe PT_LOAD is not 16 KiB-compatible.")
            loads.append({"offset": offset, "virtualAddress": address, "fileBytes": size,
                          "memoryBytes": memory, "alignment": alignment, "flags": flags})
        elif kind == 3:
            raw = data[offset:offset + size]
            require(raw == b"/system/bin/linker64\0", "Unexpected ELF PT_INTERP.")
            interpreters.append(raw[:-1].decode("ascii"))
    require(len(interpreters) == 1 and loads
            and any(row["flags"] & 1 and row["virtualAddress"] <= entry
                    < row["virtualAddress"] + row["memoryBytes"] for row in loads),
            "Probe lacks one Android interpreter or executable entry segment.")
    return {"type": "ET_DYN", "machine": "x86_64", "entry": entry,
            "interpreter": interpreters[0], "loads": loads}


def manifest_elements(data: bytes) -> list[dict]:
    """Read bounded Android binary XML, using attribute namespaces and value types."""
    require(8 <= len(data) <= 4 * 1024 * 1024, "Invalid manifest size")
    kind, header, size = struct.unpack_from("<HHI", data)
    require(kind == 3 and header == 8 and size == len(data), "Expected binary Android XML")
    strings: list[str] = []
    stack: list[str] = []
    elements: list[dict] = []

    def text(index: int) -> str:
        require(0 <= index < len(strings), "Invalid XML string index")
        return strings[index]

    offset = header
    while offset < size:
        require(offset + 8 <= size, "Truncated XML chunk")
        tag, head, length = struct.unpack_from("<HHI", data, offset)
        end = offset + length
        require(8 <= head <= length and end <= size, "Invalid XML chunk bounds")
        if tag == 1:
            require(not strings and head >= 28, "Invalid/repeated XML string pool")
            count, styles, flags, start, style_start = struct.unpack_from("<IIIII", data, offset + 8)
            require(count <= 16384 and head + 4 * (count + styles) <= start <= length,
                    "Invalid XML string pool index")
            string_end = offset + (style_start or length)
            require(offset + start <= string_end <= end, "Invalid XML string data")

            def pool_length(position: int, utf8: bool) -> tuple[int, int]:
                width = 1 if utf8 else 2
                require(position + width <= string_end, "Truncated XML string length")
                value = int.from_bytes(data[position:position + width], "little")
                position += width
                high = 0x80 if utf8 else 0x8000
                if value & high:
                    require(position + width <= string_end, "Truncated XML long string length")
                    value = ((value & (high - 1)) << (8 if utf8 else 16)) | int.from_bytes(
                        data[position:position + width], "little")
                    position += width
                return value, position

            for index in range(count):
                position = offset + start + struct.unpack_from("<I", data, offset + head + index * 4)[0]
                require(offset + start <= position < string_end, "XML string escaped pool")
                utf8 = bool(flags & 0x100)
                units, position = pool_length(position, utf8)
                byte_count, position = pool_length(position, True) if utf8 else (units * 2, position)
                terminator = 1 if utf8 else 2
                require(position + byte_count + terminator <= string_end
                        and data[position + byte_count:position + byte_count + terminator] == b"\0" * terminator,
                        "Truncated/unterminated XML string")
                value = data[position:position + byte_count].decode("utf-8" if utf8 else "utf-16le", "strict")
                require(len(value.encode("utf-16le")) // 2 == units, "XML string length mismatch")
                strings.append(value)
        elif tag == 0x102:
            require(head == 16 and length >= 36 and len(elements) < 4096, "Invalid XML element")
            name = text(struct.unpack_from("<I", data, offset + 20)[0])
            attr_start, attr_size, attr_count = struct.unpack_from("<HHH", data, offset + 24)
            begin = offset + 16 + attr_start
            require(attr_start >= 20 and attr_size >= 20 and attr_count <= 256
                    and begin + attr_size * attr_count <= end, "Invalid XML attributes")
            attributes = {}
            for index in range(attr_count):
                at = begin + index * attr_size
                namespace, key, raw = struct.unpack_from("<III", data, at)
                value_size, reserved, value_type, value = struct.unpack_from("<HBBI", data, at + 12)
                require(value_size == 8 and reserved == 0, "Invalid XML typed value")
                attr_key = ("" if namespace == 0xffffffff else text(namespace), text(key))
                require(attr_key not in attributes, "Duplicate manifest attribute")
                if value_type == 3:
                    decoded = text(value)
                elif value_type == 0x12:
                    require(value in (0, 0xffffffff), "Invalid manifest boolean")
                    decoded = value != 0
                else:
                    decoded = value
                if raw != 0xffffffff and value_type == 3:
                    require(text(raw) == decoded, "Manifest raw/typed string mismatch")
                attributes[attr_key] = decoded
            elements.append({"name": name, "parent": stack[-1] if stack else None, "attrs": attributes})
            stack.append(name)
        elif tag == 0x103:
            require(head == 16 and length >= 24 and stack, "Invalid XML end element")
            require(stack.pop() == text(struct.unpack_from("<I", data, offset + 20)[0]),
                    "Mismatched XML elements")
        else:
            require(tag in (0x180, 0x100, 0x101, 0x104), "Unknown manifest chunk")
        offset = end
    require(offset == size and not stack and elements, "Incomplete manifest")
    return elements


def apk_evidence(path: Path, probe: bytes, is_test: bool) -> dict:
    with zipfile.ZipFile(path) as archive:
        entries = archive.infolist()
        require(len(entries) <= 100000, "Oversized APK member inventory")
        manifests = [info for info in entries if info.filename == "AndroidManifest.xml"]
        require(len(manifests) == 1 and manifests[0].file_size <= 4 * 1024 * 1024,
                "Missing/duplicate/oversized APK manifest")
        elements = manifest_elements(archive.read(manifests[0]))
        roots = [node for node in elements if node["parent"] is None]
        require(len(roots) == 1 and roots[0]["name"] == "manifest", "Invalid manifest root")
        package = roots[0]["attrs"].get(("", "package"))
        require(package == (TEST_PACKAGE if is_test else TARGET), "Wrong APK package identity")
        require((ANDROID_NS, "sharedUserId") not in roots[0]["attrs"], "Shared UID is not permitted")
        applications = [node for node in elements if node["name"] == "application" and node["parent"] == "manifest"]
        require(len(applications) == 1, "APK must have one application")
        application = applications[0]["attrs"]
        probes = [info for info in entries
                  if info.filename.replace("\\", "/").rstrip("/").split("/")[-1] == PROBE_NAME]
        if is_test:
            require(not probes, "Instrumentation APK must contain no probe member")
            runners = [node["attrs"] for node in elements
                       if node["name"] == "instrumentation" and node["parent"] == "manifest"]
            require(len(runners) == 1 and runners[0].get((ANDROID_NS, "name")) == RUNNER
                    and runners[0].get((ANDROID_NS, "targetPackage")) == TARGET,
                    "Test APK does not declare the fixed runner/target")
            return {"package": package, "runner": RUNNER, "targetPackage": TARGET, "probeMembers": 0}
        require(application.get((ANDROID_NS, "debuggable")) is True
                and application.get((ANDROID_NS, "extractNativeLibs")) is True,
                "Target APK must be debug and extract native libraries")
        require(len(probes) == 1 and probes[0].filename == PROBE_MEMBER, "Target APK probe is missing/ambiguous")
        member = probes[0]
        require(not member.is_dir() and not member.flag_bits & 1
                and not stat.S_ISLNK(member.external_attr >> 16) and member.file_size == len(probe),
                "Invalid target APK probe member")
        packaged = archive.read(member)
        require(packaged == probe, "Packaged probe differs from independently built PIE")
        return {"package": package, "debuggable": True, "extractNativeLibs": True,
                "member": {"name": member.filename, "bytes": len(packaged),
                           "sha256": hashlib.sha256(packaged).hexdigest(), "crc32": member.CRC}}


def exact_object(value: object, keys: set[str], label: str) -> dict:
    require(type(value) is dict and set(value) == keys, "Wrong/missing fields in " + label)
    return value


def integer(value: object, label: str, minimum: int = 0, maximum: int = 0x7fffffff) -> int:
    require(type(value) is int and minimum <= value <= maximum, "Invalid integer: " + label)
    return value


def ticks(value: object, label: str) -> int:
    require(type(value) is str and re.fullmatch(r"[1-9][0-9]{0,19}", value), "Invalid start ticks: " + label)
    number = int(value)
    require(number <= 0xffffffffffffffff, "Overflowed start ticks: " + label)
    return number


def strict_json(text: str) -> dict:
    require(len(text.encode("utf-8", "strict")) <= 96 * 1024, "Oversized proof JSON")

    def pairs(items: list[tuple[str, object]]) -> dict:
        result = {}
        for key, value in items:
            require(key not in result, "Duplicate JSON key: " + key)
            result[key] = value
        return result

    def reject(value: str) -> None:
        raise Failure("Non-integer/nonfinite proof number: " + value)

    value = json.loads(text, object_pairs_hook=pairs, parse_float=reject, parse_constant=reject)
    budget = 4096

    def visit(node: object, depth: int) -> None:
        nonlocal budget
        budget -= 1
        require(depth <= 16 and budget >= 0, "Proof JSON exceeds structural bounds")
        if isinstance(node, dict):
            for key, item in node.items():
                key.encode("utf-8", "strict")
                visit(item, depth + 1)
        elif isinstance(node, list):
            for item in node:
                visit(item, depth + 1)
        elif isinstance(node, str):
            node.encode("utf-8", "strict")
    visit(value, 0)
    require(type(value) is dict, "Proof JSON root is not an object")
    return value


def instrumentation_proof(output: bytes) -> dict:
    text = output.decode("utf-8", "strict").replace("\r\n", "\n")
    require("\0" not in text and "\r" not in text, "Invalid instrumentation transcript encoding")
    require(not re.search(r"(?m)^INSTRUMENTATION_(?:FAILED|ABORTED):", text), "Instrumentation failed/aborted")
    statuses: list[tuple[dict, int]] = []
    current: dict[str, str] = {}
    results: dict[str, str] = {}
    continuation: tuple[dict, str] | None = None
    final_codes = []
    for line in text.splitlines():
        if line.startswith("INSTRUMENTATION_STATUS: ") or line.startswith("INSTRUMENTATION_RESULT: "):
            require(not final_codes, "Instrumentation data after final result")
            status = line.startswith("INSTRUMENTATION_STATUS: ")
            raw = line.split(": ", 1)[1]
            require("=" in raw, "Malformed instrumentation field")
            key, value = raw.split("=", 1)
            destination = current if status else results
            require(key not in destination, "Duplicate instrumentation field: " + key)
            destination[key] = value
            continuation = (destination, key)
        elif line.startswith("INSTRUMENTATION_STATUS_CODE: "):
            require(not final_codes, "Status after final instrumentation code")
            raw = line.split(": ", 1)[1]
            require(re.fullmatch(r"-?[0-9]+", raw), "Invalid instrumentation status code")
            statuses.append((current, int(raw)))
            current, continuation = {}, None
        elif line.startswith("INSTRUMENTATION_CODE: "):
            require(not current and not final_codes, "Incomplete/duplicate instrumentation final code")
            raw = line.split(": ", 1)[1]
            require(re.fullmatch(r"-?[0-9]+", raw), "Invalid final instrumentation code")
            final_codes.append(int(raw))
            continuation = None
        elif continuation is not None:
            destination, key = continuation
            require(key in {"stream", "stack"} or not line.strip(), "Multiline proof/nonstream status is invalid")
            destination[key] += "\n" + line
        else:
            require(not line.strip(), "Unexpected instrumentation transcript line")
    for fields, code in statuses:
        if "qfliOwnershipDiagnostic" in fields or code < 0:
            detail = fields.get("qfliOwnershipDiagnostic") or fields.get("stack") or fields.get("stream", "")
            raise Failure(f"Instrumentation status {code}: {detail[:8192]}")
    require(not current and final_codes == [-1], "Instrumentation did not finish successfully")
    require(set(results) == {"stream"} and re.search(r"(?m)^OK \(1 test\)\s*$", results["stream"]),
            "Instrumentation must report OK (1 test)")
    require(not re.search(r"FAILURES|INSTRUMENTATION_FAILED|Process crashed", results["stream"]),
            "Instrumentation result contains a failure")
    starts, finishes, proofs = [], [], []
    for index, (fields, code) in enumerate(statuses):
        require(code in (0, 1), "Instrumentation reported test failure")
        require("qfliOwnershipDiagnostic" not in fields, "Instrumentation reported native failure diagnostics")
        if "qfliOwnershipProof" in fields:
            require(code == 0, "Proof status must have code zero")
            proofs.append((index, fields["qfliOwnershipProof"]))
        if "class" in fields or "test" in fields:
            require(fields.get("class") == TEST_CLASS and fields.get("test") == TEST_METHOD
                    and fields.get("numtests") == "1" and fields.get("current") == "1",
                    "Unexpected instrumentation test identity/count")
            (starts if code == 1 else finishes).append(index)
    require(len(starts) == len(finishes) == len(proofs) == 1
            and starts[0] < proofs[0][0] < finishes[0],
            "Need one named test start, one proof and one actual test success")
    return strict_json(proofs[0][1])


def verify_census(value: object, fixture_ids: list[int]) -> None:
    stages = {"preflight": [], "beforeRootExit": fixture_ids[:1],
              "afterRootExit": fixture_ids, "beforeTerm": fixture_ids,
              "beforeKill": fixture_ids, "afterCleanup": []}
    census = exact_object(value, set(stages) | {"method", "claim", "universalCompleteness",
                          "preflightWait", "beforeAdoptionWaits"}, "childCensus")
    require(census["method"] == "proc-numeric-pid-ppid"
            and census["claim"] == "fixed-three-fixtures"
            and census["universalCompleteness"] is False,
            "Census must retain its bounded fixed-fixture scope")
    for name, expected in stages.items():
        stage = exact_object(census[name], {"matchedPids", "directoryReadComplete", "selfObserved",
                             "numericEntries", "parsedStats", "skippedStats"}, "census." + name)
        matches = stage["matchedPids"]
        require(type(matches) is list and len(matches) == len(expected), "Wrong census size: " + name)
        require(sorted(integer(item, "census pid", 2) for item in matches) == sorted(expected),
                "Census differs from the independent fixture set: " + name)
        require(stage["directoryReadComplete"] is True and stage["selfObserved"] is True,
                "Incomplete census: " + name)
        entries = integer(stage["numericEntries"], name + ".numericEntries", 1, 32768)
        parsed = integer(stage["parsedStats"], name + ".parsedStats", len(expected) + 1, entries)
        skipped = exact_object(stage["skippedStats"], {"enoent", "esrch", "eacces", "eperm"},
                               name + ".skippedStats")
        require(parsed + sum(integer(count, name + ".skippedStats." + key, 0, entries)
                             for key, count in skipped.items()) == entries,
                "Census stat accounting differs from directory entries: " + name)
    preflight = exact_object(census["preflightWait"], {"return", "errno"}, "preflightWait")
    require(integer(preflight["return"], "preflightWait.return", -1) == -1
            and integer(preflight["errno"], "preflightWait.errno") == 10,
            "Preflight lacks non-reaping ECHILD evidence")
    waits = census["beforeAdoptionWaits"]
    require(type(waits) is list and len(waits) == 2, "Missing before-adoption negative controls")
    waited_ids = []
    for raw in waits:
        wait = exact_object(raw, {"pid", "return", "errno"}, "beforeAdoptionWait")
        waited_ids.append(integer(wait["pid"], "beforeAdoptionWait.pid", 2))
        require(integer(wait["return"], "beforeAdoptionWait.return", -1) == -1
                and integer(wait["errno"], "beforeAdoptionWait.errno") == 10,
                "Leaf was not rejected as a non-child before adoption")
    require(sorted(waited_ids) == sorted(fixture_ids[1:]), "Negative controls do not identify both leaves")


def verify_proof(proof: dict, uid: int, installed: str, expected_hash: str,
                 api: int, page_size: int) -> None:
    wrapper_keys = {"schema", "scope", "native", "targetPackage", "targetUid", "installedPath",
                    "installedSha256", "api", "abi"}
    exact_object(proof, wrapper_keys, "instrumentation wrapper")
    require(integer(proof["schema"], "wrapper.schema") == 1 and proof["scope"] == SCOPE,
            "Wrong wrapper schema/scope")
    require(proof["targetPackage"] == TARGET and proof["installedPath"] == installed
            and proof["installedSha256"] == expected_hash and proof["abi"] == "x86_64",
            "Wrapper package/path/hash/ABI mismatch")
    require(integer(proof["targetUid"], "targetUid", 10000, 99999) == uid
            and integer(proof["api"], "api") == api, "Wrapper UID/API mismatch")
    native = exact_object(proof["native"], BOOLEAN_FIELDS | {"schema", "scope", "uid", "pid", "pageSize", "observations"}, "native")
    require(integer(native["schema"], "native.schema") == 1 and native["scope"] == SCOPE,
            "Wrong native schema/scope")
    require(integer(native["uid"], "native.uid", 10000, 99999) == uid
            and integer(native["pageSize"], "native.pageSize") == page_size, "Native UID/page-size mismatch")
    for name in BOOLEAN_FIELDS:
        require(native[name] is True, "Native assertion missing/false/wrong-typed: " + name)
    pid = integer(native["pid"], "probe pid", 2)
    observations = exact_object(native["observations"], {"probeStartTicks", "elapsedMs", "leader", "groupChild",
        "escapedChild", "childCensus", "heldPipes", "finalPipes", "finalWait"}, "observations")
    probe_ticks = ticks(observations["probeStartTicks"], "probe")
    integer(observations["elapsedMs"], "elapsedMs", 0, 45000)
    leader = exact_object(observations["leader"], {"pid", "startTicks", "pgid", "sid", "waitidCode", "waitidStatus",
                                                  "waitStatus", "pinnedAtGroupKill"}, "leader")
    leader_pid = integer(leader["pid"], "leader.pid", 2)
    require(integer(leader["pgid"], "leader.pgid", 2) == leader_pid
            and integer(leader["sid"], "leader.sid", 2) == leader_pid
            and ticks(leader["startTicks"], "leader") >= probe_ticks, "Leader identity/session mismatch")
    require(leader["pinnedAtGroupKill"] is True, "Leader not pinned at group KILL")
    for name, expected in (("waitidCode", 1), ("waitidStatus", 23), ("waitStatus", 5888)):
        require(integer(leader[name], "leader." + name) == expected, "Wrong leader wait: " + name)
    ids = [pid, leader_pid]
    for role in ("groupChild", "escapedChild"):
        child = exact_object(observations[role], {"pid", "startTicks", "pgid", "sid", "adoptedBy", "termAcknowledged",
            "termSignal", "killSignal", "waitidCode", "waitidStatus", "waitStatus"}, role)
        child_pid = integer(child["pid"], role + ".pid", 2)
        ids.append(child_pid)
        require(ticks(child["startTicks"], role) >= ticks(leader["startTicks"], "leader"), "Child predates leader")
        expected_group = leader_pid if role == "groupChild" else child_pid
        require(integer(child["pgid"], role + ".pgid", 2) == expected_group
                and integer(child["sid"], role + ".sid", 2) == expected_group
                and integer(child["adoptedBy"], role + ".adoptedBy", 2) == pid,
                "Child group/session/adoption mismatch: " + role)
        require(child["termAcknowledged"] is True, "Child did not acknowledge TERM")
        for name, expected in (("termSignal", 15), ("killSignal", 9), ("waitidCode", 2), ("waitidStatus", 9), ("waitStatus", 9)):
            require(integer(child[name], role + "." + name) == expected, "Wrong child signal/wait: " + role + "." + name)
    require(len(set(ids)) == 4, "Probe/fixture PIDs are not distinct")
    verify_census(observations["childCensus"], ids[1:])
    expected_held = {"stdoutRead": -1, "stdoutErrno": 11, "stderrRead": -1, "stderrErrno": 11,
                     "stdoutBytes": 4, "stderrBytes": 4}
    held = exact_object(observations["heldPipes"], set(expected_held), "heldPipes")
    for name, expected in expected_held.items():
        require(integer(held[name], "heldPipes." + name, -1) == expected, "Wrong held-pipe observation: " + name)
    final_pipes = exact_object(observations["finalPipes"], {"stdoutRead", "stderrRead"}, "finalPipes")
    for name in final_pipes:
        require(integer(final_pipes[name], "finalPipes." + name) == 0, "Missing native pipe EOF")
    final_wait = exact_object(observations["finalWait"], {"return", "errno"}, "finalWait")
    require(integer(final_wait["return"], "finalWait.return", -1) == -1
            and integer(final_wait["errno"], "finalWait.errno") == 10, "Missing ECHILD wait evidence")


class Device:
    def __init__(self, commands: Commands, adb: str, serial: str):
        self.commands = commands
        self.prefix = [adb, "-s", serial]

    def shell(self, args: list[str], label: str, timeout: float = 15.0) -> bytes:
        return self.commands.checked(self.prefix + ["shell", "-T", "-e", "none", "-n", shlex.join(args)], label, timeout)

    def text(self, args: list[str], label: str) -> str:
        return self.shell(args, label).decode("utf-8", "strict").strip()

    def package_apk(self, package: str, expected: dict, label: str) -> str:
        lines = self.text(["pm", "path", package], label + "-path").splitlines()
        require(len(lines) == 1 and lines[0].startswith("package:"), "Expected one installed base APK: " + package)
        path = lines[0][8:]
        # PackageManager adds a randomized ~~ parent on newer Android versions.
        location = PurePosixPath(path)
        components = location.parts
        require(str(location) == path and components[:3] == ("/", "data", "app")
                and components[-1] == "base.apk" and len(components) in (5, 6)
                and all(part not in (".", "..") and re.fullmatch(r"[A-Za-z0-9_+=.~\-]+", part)
                        for part in components[3:-1]), "Unexpected installed APK path: " + path)
        digest = self.text(["sha256sum", path], label + "-sha256").split()
        require(len(digest) == 2 and digest == [expected["sha256"], path], "Installed APK differs from supplied APK")
        return path


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--probe", type=Path, required=True)
    parser.add_argument("--target-apk", type=Path, required=True)
    parser.add_argument("--test-apk", type=Path, required=True)
    parser.add_argument("--expected-api", type=int, choices=(29, 35), required=True)
    parser.add_argument("--expected-page-size", type=int, choices=(4096, 16384), required=True)
    parser.add_argument("--evidence", type=Path, required=True)
    return parser.parse_args()


def main() -> int:
    hosted = hosted_identity()
    args = parse_args()
    require((args.expected_api, args.expected_page_size) in ((29, 4096), (35, 16384)), "Unreviewed API/page-size tuple")
    evidence = Path(os.path.abspath(args.evidence))
    require(not any(path.is_symlink() for path in (evidence, *evidence.parents)), "Linked evidence path")
    require(not evidence.exists() or evidence.is_dir() and not any(evidence.iterdir()),
            "Evidence directory must be fresh/empty")
    evidence.mkdir(parents=True, exist_ok=True)
    report = {"schemaVersion": 1, "kind": "note-native-ownership-check", "scope": SCOPE,
              "status": "failed", "startedAt": utc(), "hosted": hosted,
              "expectedApi": args.expected_api, "expectedPageSize": args.expected_page_size,
              "nativeOwnershipFeasibility": False, "rendererAcceptance": False,
              "nextUidAcceptance": False, "productRuntimeAcceptance": False,
              "productExtensionParity": False, "releaseAcceptance": False}
    commands = Commands(evidence)
    try:
        root = Path(__file__).resolve().parents[2]
        sources = ["tool/ci/check_note_native_ownership.py", "tool/ci/test_note_native_ownership.py",
                   "tool/ci/native/note_ownership_probe.c",
                   "android/app/src/androidTest/java/com/azurekiln/qfli/note/NativeOwnershipTest.java",
                   "android/app/src/androidTest/AndroidManifest.xml",
                   "android/app/build.gradle.kts", ".github/workflows/note-native-ownership.yml",
                   ".trellis/tasks/12-02-cross-app-toolchains/research/native-ownership-slice.md"]
        report["sourceFiles"] = {path: file_identity(root / path) for path in sources}
        paths = {"probe": absolute_input(args.probe), "targetApk": absolute_input(args.target_apk),
                 "testApk": absolute_input(args.test_apk)}
        require(len(set(paths.values())) == 3 and evidence not in paths.values(), "Inputs must be distinct")
        inputs = {name: file_identity(path, MAX_PROBE if name == "probe" else 1024 * 1024 * 1024)
                  for name, path in paths.items()}
        report["inputs"] = inputs
        probe = paths["probe"].read_bytes()
        report["elf"] = elf_evidence(probe)
        report["targetApk"] = apk_evidence(paths["targetApk"], probe, False)
        report["testApk"] = apk_evidence(paths["testApk"], probe, True)
        adb = shutil.which("adb")
        require(adb is not None, "ADB must already be installed on the hosted runner")
        adb = str(Path(adb).resolve())
        report["adb"] = file_identity(Path(adb))
        commands.checked([adb, "version"], "adb-version")
        devices = commands.checked([adb, "devices", "-l"], "adb-devices", quiet_error=False).decode("ascii", "strict")
        online = [row.split()[0] for row in devices.splitlines()[1:]
                  if len(row.split()) >= 2 and row.split()[1] == "device"]
        serial = os.environ.get("ANDROID_SERIAL", "")
        if not serial:
            require(len(online) == 1, "Expected one online emulator")
            serial = online[0]
        require(re.fullmatch(r"emulator-[0-9]+", serial) and online == [serial], "Expected one dedicated emulator")
        device = Device(commands, adb, serial)
        require(device.text(["am", "get-current-user"], "device-user") == "0", "This gate requires Android user zero")
        observed = {"serial": serial}
        for name, command in (("api", ["getprop", "ro.build.version.sdk"]),
                              ("abi", ["getprop", "ro.product.cpu.abi"]), ("machine", ["uname", "-m"]),
                              ("pageSize", ["getconf", "PAGE_SIZE"]), ("boot", ["getprop", "sys.boot_completed"]),
                              ("bootId", ["cat", "/proc/sys/kernel/random/boot_id"])):
            observed[name] = device.text(command, "device-" + name.lower())
        report["device"] = observed
        require(observed["api"] == str(args.expected_api) and observed["pageSize"] == str(args.expected_page_size)
                and observed["abi"] == observed["machine"] == "x86_64" and observed["boot"] == "1",
                "Live emulator API/ABI/page size/boot mismatch")
        require(re.fullmatch(r"[0-9a-f-]{36}", observed["bootId"]), "Missing boot identity")
        for name, label in (("targetApk", "install-target"), ("testApk", "install-test")):
            out = commands.checked(device.prefix + ["install", "-r", "-t", str(paths[name])], label, 120, quiet_error=False)
            require(re.search(rb"(?m)^Success\r?$", out), "ADB install did not report success")
        installed_apk = device.package_apk(TARGET, inputs["targetApk"], "target-apk")
        report["installedTargetApk"] = installed_apk
        report["installedTestApk"] = device.package_apk(TEST_PACKAGE, inputs["testApk"], "test-apk")
        packages = device.text(["pm", "list", "packages", "-U", "--user", "0", TARGET], "target-uid")
        matches = re.findall(r"(?m)^package:" + re.escape(TARGET) + r" uid:([0-9]+)\s*$", packages)
        require(len(matches) == 1, "Target UID unavailable/ambiguous")
        uid = integer(int(matches[0]), "installed target UID", 10000, 99999)
        report["targetUid"] = uid
        registration = device.text(["pm", "list", "instrumentation", TARGET], "instrumentation-registration")
        require(registration.splitlines() == ["instrumentation:%s/%s (target=%s)" % (TEST_PACKAGE, RUNNER, TARGET)],
                "Installed instrumentation runner/target differs")
        installed = str(PurePosixPath(installed_apk).parent / "lib/x86_64" / PROBE_NAME)
        report["expectedInstalledPath"] = installed
        require(device.text(["readlink", "-f", installed], "probe-canonical-path") == installed,
                "Installed probe path is not its canonical target-native-library path")
        device.shell(["test", "-x", installed], "probe-executable")
        expected_hash = inputs["probe"]["sha256"]
        digest = device.text(["sha256sum", installed], "probe-sha256-before").split()
        require(digest == [expected_hash, installed], "Installed probe differs from built/APK bytes")
        output = device.shell(["am", "instrument", "-w", "-r", "-e", "class", TEST_CLASS + "#" + TEST_METHOD,
                               "-e", "expected_probe_sha256", expected_hash, TEST_PACKAGE + "/" + RUNNER],
                              "instrumentation", 90)
        proof = instrumentation_proof(output)
        write_json(evidence / "instrumentation-proof.json", proof)
        verify_proof(proof, uid, installed, expected_hash, args.expected_api, args.expected_page_size)
        report["proof"] = proof
        require(device.text(["sha256sum", installed], "probe-sha256-after").split() == [expected_hash, installed],
                "Installed probe changed during instrumentation")
        require(device.text(["cat", "/proc/sys/kernel/random/boot_id"], "device-boot-id-after") == observed["bootId"],
                "Emulator rebooted during instrumentation")
        for name, path in paths.items():
            require(file_identity(path) == inputs[name], "Host input changed during gate: " + name)
        for relative, identity in report["sourceFiles"].items():
            require(file_identity(root / relative) == identity, "Source input changed during gate: " + relative)
        report["status"] = "passed"
        report["nativeOwnershipFeasibility"] = True
    except (Failure, OSError, ValueError, KeyError, TypeError, struct.error, zipfile.BadZipFile,
            subprocess.SubprocessError) as error:
        report["error"] = {"type": type(error).__name__, "message": str(error)}
        print("Native ownership gate failed: " + str(error), file=sys.stderr)
    finally:
        report["commands"] = commands.records
        report["finishedAt"] = utc()
        write_json(evidence / "native-ownership-result.json", report)
        print(json.dumps({"kind": report["kind"], "scope": SCOPE, "status": report["status"],
                          "hosted": hosted, "expectedApi": args.expected_api,
                          "expectedPageSize": args.expected_page_size,
                          "evidence": file_identity(evidence / "native-ownership-result.json"),
                          "rendererAcceptance": False, "nextUidAcceptance": False,
                          "productRuntimeAcceptance": False, "releaseAcceptance": False}, sort_keys=True), flush=True)
    return 0 if report["status"] == "passed" else 1


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (Failure, OSError, ValueError) as error:
        print("FAIL: " + str(error), file=sys.stderr)
        raise SystemExit(1)
