#!/usr/bin/env python3
"""Build the pinned Dart Android runtime and record real ELF evidence.

Hosted GitHub Actions only. This driver downloads nothing itself: the workflow
materializes the pinned Dart checkout and its dependencies, then passes that
path here.

The output is feasibility evidence, not a product runtime. It emits no release
manifest, no candidate archive, and no runtime-execution or preview claim.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from datetime import datetime, timezone
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys

DART_REF = "fa8c1270c374c1346931583a17c3b7f278d3822d"
FLUTTER_REF = "ae9b586f34a8443573f82ef57c3bf914a908cbf7"
NEXT_CONTRACT = "67b384e0be946af43796852ceb920f15ee0b5c42"
NOTE_BASELINE = "2cba0d0e5bc2c779ea6c6afdda698a5855566326"

MIN_PAGE_ALIGNMENT = 16384
SOURCE_INTENDED_ALIGNMENT = 65536
ANDROID_LINKER64 = "/system/bin/linker64"
HOST_TOOLCHAIN = "//build/toolchain/linux:clang_x64"
# Canonical identity is the numeric e_machine. Display names are only labels.
EM_AARCH64 = 0xB7
EM_X86_64 = 0x3E
EM_NAMES = {EM_X86_64: "EM_X86_64", EM_AARCH64: "EM_AARCH64"}
ARCH_ROWS = {
    "arm64": {
        "abi": "arm64-v8a",
        "out": "out/ProductAndroidARM64",
        "machine": EM_AARCH64,
    },
    "x64": {
        "abi": "x86_64",
        "out": "out/ProductAndroidX64",
        "machine": EM_X86_64,
    },
}
ANDROID_TARGETS = (
    "//runtime/bin:dartvm",
    "//runtime/bin:dartaotruntime",
    "//runtime/bin:gen_snapshot(%s)" % HOST_TOOLCHAIN,
    "//runtime/vm:vm_platform",
)
# At DART_REF, runtime/vm/BUILD.gn defines vm_platform with the
# gen_vm_platform/compile_platform templates. GN exposes the action's build-graph
# alias through `gn ls --as=output`; the pinned template's concrete outputs are
# root_out_dir/vm_platform.dill and root_out_dir/vm_outline.dill.
VM_PLATFORM_TARGET = "//runtime/vm:vm_platform"
VM_PLATFORM_GRAPH_OUTPUT = "phony/runtime/vm/vm_platform"
VM_PLATFORM_CONCRETE_OUTPUTS = ("vm_platform.dill", "vm_outline.dill")
UNSET_ENV = (
    "DART_GN_ARGS",
    "DART_USE_TOOLCHAIN",
    "DART_USE_SYSROOT",
    "DART_USE_CRASHPAD",
)
MAX_LOG_BYTES = 32 * 1024 * 1024
RENDERER_INPUTS = (
    "tool/renderer/bin/render_snapshot.dart",
    "tool/renderer/src/backend_protocol.dart",
    "tool/renderer/pubspec.yaml",
    "tool/renderer/pubspec.lock",
    "lib/markdown/md_snapshot_renderer.dart",
    "lib/markdown/md_export.dart",
    "lib/markdown/md_analysis.dart",
    "lib/markdown/md_resource_policy.dart",
    "lib/markdown/md_syntax.dart",
)


def fail(message: str) -> None:
    raise SystemExit("FAIL: %s" % message)


def elapsed() -> str:
    return datetime.now(timezone.utc).isoformat()


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def clean_env() -> dict:
    env = {key: value for key, value in os.environ.items() if key not in UNSET_ENV}
    env.setdefault("PYTHONUNBUFFERED", "1")
    return env


def require_hosted() -> None:
    """Refuse to run outside the GitHub-hosted execution contract."""
    if os.environ.get("GITHUB_ACTIONS") != "true":
        fail("GITHUB_ACTIONS must be true; this driver is hosted-only")
    if os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
        fail(
            "RUNNER_ENVIRONMENT must be github-hosted, got %r"
            % os.environ.get("RUNNER_ENVIRONMENT")
        )


def note_ref(evidence: Path) -> str:
    """Record the actual Note checkout revision, separately from its baseline."""
    head = subprocess.run(
        ["git", "rev-parse", "HEAD"],
        cwd=str(Path(__file__).resolve().parents[2]),
        env=clean_env(),
        capture_output=True,
        text=True,
    )
    resolved = head.stdout.strip() if head.returncode == 0 else "unavailable"
    event_name = os.environ.get("GITHUB_EVENT_NAME", "")
    record = {
        "noteCheckoutRef": resolved,
        "noteCheckoutKind": "actual-workflow-checkout",
        "noteBaselineRef": NOTE_BASELINE,
        "noteBaselineKind": "historical-renderer-source-baseline",
        "githubSha": os.environ.get("GITHUB_SHA", ""),
        "githubRef": os.environ.get("GITHUB_REF", ""),
        "githubEventName": event_name,
        "pullRequestHeadSha": os.environ.get("PR_HEAD_SHA", ""),
        "workflowRunId": os.environ.get("GITHUB_RUN_ID", ""),
        "workflowRunAttempt": os.environ.get("GITHUB_RUN_ATTEMPT", ""),
        "workflowJob": os.environ.get("GITHUB_JOB", ""),
        "note": (
            "A pull_request event checks out a synthetic merge commit, so "
            "githubSha, pullRequestHeadSha and noteCheckoutRef can differ. "
            "pullRequestHeadSha is only populated for pull_request events. "
            "None of these values is the historical renderer baseline "
            "recorded separately as noteBaselineRef."
        ),
    }
    if event_name == "pull_request" and not record["pullRequestHeadSha"]:
        fail("pull_request run without PR_HEAD_SHA; event evidence is incomplete")
    (evidence / "note-checkout.json").write_text(
        json.dumps(record, indent=2) + "\n", encoding="utf-8"
    )
    return resolved


def run(command: list, cwd: Path, log: Path) -> str:
    """Run one hosted command, keep a bounded transcript, fail on nonzero."""
    log.parent.mkdir(parents=True, exist_ok=True)
    print("+ %s" % " ".join(str(part) for part in command), flush=True)
    with log.open("wb") as stream:
        process = subprocess.Popen(
            [str(part) for part in command],
            cwd=str(cwd),
            env=clean_env(),
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
        )
        if process.stdout is None:
            fail("could not capture output of %s" % command[0])
        for chunk in iter(lambda: process.stdout.read(64 * 1024), b""):
            sys.stdout.buffer.write(chunk)
            sys.stdout.buffer.flush()
            if stream.tell() < MAX_LOG_BYTES:
                stream.write(chunk)
        code = process.wait()
    if code:
        fail("%s exited %d; transcript %s" % (command[0], code, log))
    return log.read_text(encoding="utf-8", errors="replace")


# ---------------------------------------------------------------- source identity


def check_source(dart_root: Path, evidence: Path) -> dict:
    """Require the exact pinned Dart revision and deterministic build inputs."""
    if not (dart_root / "tools" / "build.py").is_file():
        fail("not a Dart checkout: %s" % dart_root)
    for relative in ("buildtools/gn", "buildtools/ninja/ninja"):
        if not (dart_root / relative).exists():
            fail("missing build tool after dependency setup: %s" % relative)
    for relative in (".dart_tool/package_config.json", "sdk/lib/libraries.json"):
        if not (dart_root / relative).exists():
            fail("missing generated build input: %s" % relative)
    host_clang = dart_root / "buildtools/linux-x64/clang/bin/clang"
    if not host_clang.is_file():
        fail("missing pinned host clang: buildtools/linux-x64/clang/bin/clang")

    version = (dart_root / "tools/VERSION").read_text(encoding="utf-8")
    record = {}
    for line in version.splitlines():
        fields = line.split()
        if len(fields) == 2 and not line.startswith("#"):
            record[fields[0]] = fields[1]
    if record.get("CHANNEL") != "stable":
        fail("pinned Dart channel is not stable: %r" % record.get("CHANNEL"))
    if (record.get("MAJOR"), record.get("MINOR"), record.get("PATCH")) != (
        "3",
        "14",
        "0",
    ):
        fail("pinned Dart is not 3.14.0: %r" % record)

    head = subprocess.run(
        ["git", "rev-parse", "HEAD"],
        cwd=str(dart_root),
        env=clean_env(),
        capture_output=True,
        text=True,
    )
    if head.returncode:
        fail("cannot read Dart checkout HEAD: %s" % head.stderr.strip())
    resolved = head.stdout.strip()
    if resolved != DART_REF:
        fail("Dart HEAD is %s, expected %s" % (resolved, DART_REF))

    ndk = dart_root / "third_party/android_tools/ndk/source.properties"
    if not ndk.is_file():
        fail("Android NDK is absent from the pinned dependency checkout")
    note_checkout_ref = note_ref(evidence)
    checkout = json.loads(
        (evidence / "note-checkout.json").read_text(encoding="utf-8")
    )
    identity = {
        "dartRef": resolved,
        "dartVersion": ".".join(
            record.get(part, "") for part in ("MAJOR", "MINOR", "PATCH")
        ),
        "dartChannel": record.get("CHANNEL"),
        "dartVersionFile": "tools/VERSION",
        "flutterRef": FLUTTER_REF,
        "noteBaseline": NOTE_BASELINE,
        "noteBaselineKind": "historical-renderer-source-baseline",
        "noteCheckoutRef": note_checkout_ref,
        "githubSha": checkout["githubSha"],
        "githubRef": checkout["githubRef"],
        "githubEventName": checkout["githubEventName"],
        "pullRequestHeadSha": checkout["pullRequestHeadSha"],
        "workflowRunId": checkout["workflowRunId"],
        "workflowRunAttempt": checkout["workflowRunAttempt"],
        "workflowJob": checkout["workflowJob"],
        "nextContractRef": NEXT_CONTRACT,
        "ndkSourceProperties": ndk.read_text(encoding="utf-8", errors="replace").splitlines(),
        "ndkSourcePropertiesSha256": sha256(ndk),
        "packageConfigSha256": sha256(dart_root / ".dart_tool/package_config.json"),
        "gnSha256": sha256(dart_root / "buildtools/gn"),
        "ninjaSha256": sha256(dart_root / "buildtools/ninja/ninja"),
        "hostClangSha256": sha256(host_clang),
        "runnerImage": os.environ.get("ImageOS", ""),
        "runnerVersion": os.environ.get("ImageVersion", ""),
        "hostPlatform": platform.platform(),
        "pythonVersion": platform.python_version(),
    }
    (evidence / "source-identity.json").write_text(
        json.dumps(identity, indent=2) + "\n", encoding="utf-8"
    )
    return identity


# ------------------------------------------------------- GN configuration and mapping


def configure(dart_root: Path, evidence: Path, out_dir: str, arch: str) -> None:
    """Generate the Android GN configuration through the pinned wrapper."""
    command = [
        sys.executable,
        "tools/gn.py",
        "--os=android",
        "--arch=%s" % arch,
        "--mode=product",
        "--sanitizer=none",
        "--no-rbe",
    ]
    run(command, dart_root, evidence / "logs" / ("gn-android-%s.log" % arch))
    run(
        ["buildtools/gn", "args", out_dir, "--list"],
        dart_root,
        evidence / "logs" / ("gn-args-%s.log" % arch),
    )
    shutil.copyfile(
        dart_root / out_dir / "args.gn", evidence / ("args-%s.gn" % arch)
    )


def resolve_targets(
    dart_root: Path, evidence: Path, out_dir: str, row: str, labels: tuple
) -> dict:
    """Map GN labels to concrete Ninja output paths with the pinned GN.

    `gn ls --as=output` prints only the first output of a target, so the mapping
    is one path per label. The complete output list is retained separately in
    the `gn desc --format=json` record for each label.
    """
    mapping = {}
    lines = []
    for index, label in enumerate(labels):
        result = subprocess.run(
            ["buildtools/gn", "ls", out_dir, label, "--as=output"],
            cwd=str(dart_root),
            env=clean_env(),
            capture_output=True,
            text=True,
        )
        if result.returncode:
            fail("gn ls failed for %s: %s" % (label, result.stderr.strip()))
        outputs = [line.strip() for line in result.stdout.splitlines() if line.strip()]
        if len(outputs) != 1:
            fail("gn ls for %s returned %d outputs, expected 1" % (label, len(outputs)))
        output = outputs[0]
        if output.startswith("//") or Path(output).is_absolute():
            fail("gn ls for %s returned a non-relative output: %s" % (label, output))
        describe = subprocess.run(
            ["buildtools/gn", "desc", out_dir, label, "--format=json"],
            cwd=str(dart_root),
            env=clean_env(),
            capture_output=True,
            text=True,
        )
        if describe.returncode:
            fail("gn desc failed for %s: %s" % (label, describe.stderr.strip()))
        (evidence / ("gn-desc-%s-%d.json" % (row, index))).write_text(
            describe.stdout, encoding="utf-8"
        )
        mapping[label] = output
        lines.append("%s\t%s" % (label, output))
    (evidence / ("target-map-%s.tsv" % row)).write_text(
        "\n".join(lines) + "\n", encoding="utf-8"
    )
    return mapping


# --------------------------------------------------------------------- build


def build(dart_root: Path, evidence: Path, arch: str, outputs: list) -> None:
    """Forward resolved Ninja outputs; the wrapper does not translate labels."""
    command = [
        sys.executable,
        "tools/build.py",
        "--os=android",
        "--arch=%s" % arch,
        "--mode=product",
        "--sanitizer=none",
        "--no-rbe",
    ] + outputs
    run(command, dart_root, evidence / "logs" / ("build-android-%s.log" % arch))


# ------------------------------------------------------------------ ELF evidence

ELF_TYPES = {2: "ET_EXEC", 3: "ET_DYN"}
PT_LOAD = 1
PT_DYNAMIC = 2
PT_INTERP = 3


def read_elf(path: Path) -> dict:
    """Parse ELF headers and program headers without external tooling."""
    data = path.read_bytes()
    if len(data) < 64 or data[:4] != b"\x7fELF":
        fail("not an ELF file: %s" % path.name)
    elf_class = data[4]
    if elf_class != 2:
        fail(
            "%s is not ELF64 (class %d); Android 64-bit targets need ELF64"
            % (path.name, elf_class)
        )
    if data[5] != 1:
        fail("%s is not little-endian (EI_DATA=%d)" % (path.name, data[5]))
    if data[6] != 1:
        fail("%s has unsupported EI_VERSION=%d" % (path.name, data[6]))
    order = "little"

    def u16(offset: int) -> int:
        return int.from_bytes(data[offset : offset + 2], order)

    def u32(offset: int) -> int:
        return int.from_bytes(data[offset : offset + 4], order)

    def u64(offset: int) -> int:
        return int.from_bytes(data[offset : offset + 8], order)

    e_type = u16(16)
    e_machine = u16(18)
    e_entry = u64(24)
    e_phoff = u64(32)
    e_phentsize = u16(54)
    e_phnum = u16(56)
    if e_phentsize != 56:
        fail("%s has ELF64 e_phentsize %d, expected 56" % (path.name, e_phentsize))
    if e_phnum == 0:
        fail("%s has no program headers" % path.name)
    if e_phoff < 64 or e_phoff + e_phnum * e_phentsize > len(data):
        fail("%s has an out-of-bounds program header table" % path.name)

    loads = []
    interpreter = None
    dynamic = False
    for index in range(e_phnum):
        base = e_phoff + index * e_phentsize
        p_type = u32(base)
        p_offset = u64(base + 8)
        p_vaddr = u64(base + 16)
        p_filesz = u64(base + 32)
        p_flags = u32(base + 4)
        p_align = u64(base + 48)
        if p_filesz and p_offset + p_filesz > len(data):
            fail(
                "%s program header %d points outside the file"
                % (path.name, index)
            )
        if p_type == PT_LOAD:
            align = p_align
            loads.append(
                {
                    "index": index,
                    "offset": p_offset,
                    "vaddr": p_vaddr,
                    "filesz": p_filesz,
                    "flags": p_flags,
                    "align": align,
                    "alignIsPowerOfTwo": align > 0 and (align & (align - 1)) == 0,
                    "offsetCongruent": p_offset % MIN_PAGE_ALIGNMENT
                    == p_vaddr % MIN_PAGE_ALIGNMENT,
                    "meetsMinimum": align >= MIN_PAGE_ALIGNMENT,
                    "meetsSourceIntent": align >= SOURCE_INTENDED_ALIGNMENT,
                }
            )
        elif p_type == PT_INTERP:
            raw = data[p_offset : p_offset + p_filesz].split(b"\x00", 1)[0]
            interpreter = raw.decode("utf-8", errors="replace")
        elif p_type == PT_DYNAMIC:
            dynamic = True

    return {
        "path": path.name,
        "bytes": len(data),
        "sha256": sha256(path),
        "class": "ELF64",
        "endianness": order,
        "type": ELF_TYPES.get(e_type, "type-%d" % e_type),
        "machine": EM_NAMES.get(e_machine, "EM_%d" % e_machine),
        "machineId": e_machine,
        "entry": e_entry,
        "interpreter": interpreter,
        "hasDynamicSegment": dynamic,
        "loads": loads,
    }


def read_dynamic(path: Path, evidence: Path, tag: str) -> dict:
    """Record NEEDED entries, text relocations and RUNPATH via readelf."""
    readelf = shutil.which("readelf")
    if readelf is None:
        fail("readelf is unavailable on the hosted runner")
    result = subprocess.run(
        [readelf, "-d", "-W", str(path)], env=clean_env(), capture_output=True, text=True
    )
    if result.returncode:
        fail("readelf -d failed for %s" % path.name)
    text = result.stdout
    (evidence / ("readelf-d-%s.txt" % tag)).write_text(text, encoding="utf-8")
    needed = re.findall(r"\(NEEDED\)\s+Shared library: \[(.*?)\]", text)
    runpath = re.findall(
        r"\((?:RPATH|RUNPATH)\)\s+Library (?:rpath|runpath): \[(.*?)\]", text
    )
    # readelf prints a leading address column, e.g.
    # 0x000000000000001e (FLAGS) BIND_NOW
    flags = re.findall(r"\(FLAGS\)\s+(.*)$", text, re.MULTILINE)
    has_textrel_tag = re.search(r"(?m)^\s*0x[0-9a-f]+\s+\(TEXTREL\)", text) is not None
    flags_textrel = any("TEXTREL" in item.split() for item in flags)
    return {
        "needed": needed,
        "runpath": runpath,
        "dynamicFlags": [item.strip() for item in flags],
        "hasTextRelTag": has_textrel_tag,
        "textRelocations": has_textrel_tag or flags_textrel,
        "hasDynamicSection": "(NEEDED)" in text or "(SONAME)" in text,
    }


def assert_alignment(record: dict, arch: str, kind: str) -> None:
    """Enforce the frozen 16 KiB minimum plus offset/vaddr congruence."""
    if record["type"] != "ET_DYN":
        fail(
            "%s %s is %s; Android executables must be PIE (ET_DYN)"
            % (kind, record["path"], record["type"])
        )
    expected = ARCH_ROWS[arch]["machine"]
    if record["machineId"] != expected:
        fail(
            "%s %s e_machine is %s (%s), expected %s"
            % (
                kind,
                record["path"],
                record["machineId"],
                record["machine"],
                EM_NAMES[expected],
            )
        )
    if record["entry"] == 0:
        fail("%s %s is ET_DYN with a zero entry point" % (kind, record["path"]))
    interpreter = record["interpreter"]
    if interpreter != ANDROID_LINKER64:
        fail(
            "%s %s PT_INTERP is %r; ELF64 Android executables must name %s"
            % (kind, record["path"], interpreter, ANDROID_LINKER64)
        )
    if not record["hasDynamicSegment"]:
        fail("%s %s has no PT_DYNAMIC segment" % (kind, record["path"]))
    if record["dynamic"]["textRelocations"]:
        fail("%s %s carries text relocations" % (kind, record["path"]))
    if not record["loads"]:
        fail("%s %s has no PT_LOAD segment" % (kind, record["path"]))
    for load in record["loads"]:
        if not load["alignIsPowerOfTwo"]:
            fail(
                "%s %s PT_LOAD %d p_align %d is not a power of two"
                % (kind, record["path"], load["index"], load["align"])
            )
        if not load["meetsMinimum"]:
            fail(
                "%s %s PT_LOAD %d align %d is below %d"
                % (
                    kind,
                    record["path"],
                    load["index"],
                    load["align"],
                    MIN_PAGE_ALIGNMENT,
                )
            )
        if not load["offsetCongruent"]:
            fail(
                "%s %s PT_LOAD %d offset %d/vaddr %d are not %d-congruent"
                % (
                    kind,
                    record["path"],
                    load["index"],
                    load["offset"],
                    load["vaddr"],
                    MIN_PAGE_ALIGNMENT,
                )
            )


# ------------------------------------------------------- renderer compilation


def file_identity(path: Path) -> dict:
    if not path.is_file() or path.stat().st_size == 0:
        fail("required input or output is missing or empty: %s" % path)
    return {"path": str(path), "bytes": path.stat().st_size, "sha256": sha256(path)}


def prepare_renderer(host_sdk: Path, evidence: Path) -> dict:
    """Verify the selected host SDK and resolve only the locked renderer."""
    note_root = Path(__file__).resolve().parents[2]
    renderer = note_root / "tool/renderer"
    flutter_root = host_sdk.parents[2]
    if host_sdk != flutter_root / "bin/cache/dart-sdk":
        fail("host SDK must be the selected Flutter SDK's bin/cache/dart-sdk")
    marker = host_sdk / "revision"
    marker_identity = file_identity(marker)
    if marker.read_text(encoding="utf-8").strip() != DART_REF:
        fail("unexpected host Dart SDK archive revision marker")
    host_dart = host_sdk / "bin/dart"
    host_binary = file_identity(host_dart)
    version = subprocess.run(
        [str(flutter_root / "bin/flutter"), "--version", "--machine"],
        env=clean_env(), capture_output=True, text=True,
    )
    (evidence / "host-flutter-version.json").write_text(version.stdout, encoding="utf-8")
    (evidence / "host-flutter-version.stderr.log").write_text(version.stderr, encoding="utf-8")
    if version.returncode:
        fail("host Flutter identity command failed")
    metadata = json.loads(version.stdout)
    if metadata.get("frameworkRevision") != FLUTTER_REF:
        fail("unexpected host Flutter framework revision")
    if (metadata.get("frameworkVersion"), metadata.get("dartSdkVersion")) != ("3.50.1", "3.14.0"):
        fail("unexpected host Flutter or Dart version")
    host_version = run([host_dart, "--version"], renderer, evidence / "logs/host-dart-version.log")
    if not re.search(r"Dart SDK version: 3\.14\.0(?:\s|$)", host_version):
        fail("host Dart executable does not report Dart 3.14.0")
    snapshots = [file_identity(path) for path in sorted((host_sdk / "bin/snapshots").glob("*.snapshot"))]
    if not snapshots:
        fail("host Dart SDK has no compiler snapshots")
    auxiliary_vm = host_sdk / "bin/dartvm"
    sources = {relative: file_identity(note_root / relative) for relative in RENDERER_INPUTS}
    run([host_dart, "pub", "get", "--enforce-lockfile"], renderer, evidence / "logs/renderer-pub-get.log")
    if sources != {relative: file_identity(note_root / relative) for relative in RENDERER_INPUTS}:
        fail("renderer source or lock changed during dependency resolution")
    report = {
        "frameworkRevision": metadata["frameworkRevision"],
        "dartSdkVersion": metadata["dartSdkVersion"],
        "archiveRevision": DART_REF,
        "archiveRevisionMarker": marker_identity,
        "archiveRevisionClaim": "SDK archive marker only; no independent compiled-source provenance",
        "hostDart": host_binary,
        "hostDartVm": file_identity(auxiliary_vm) if auxiliary_vm.exists() else None,
        "hostSnapshots": snapshots,
        "rendererInputs": sources,
        "rendererPackageConfig": file_identity(renderer / ".dart_tool/package_config.json"),
    }
    (evidence / "renderer-host-inputs.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    return report


def compile_renderer(
    dart_root: Path, host_sdk: Path, evidence: Path, row: dict, identity: dict, host_inputs: dict
) -> dict:
    """Compile VM Kernel with the pinned source frontend and ABI platform."""
    note_root = Path(__file__).resolve().parents[2]
    renderer = note_root / "tool/renderer"
    abi = row["abi"]
    output = evidence / "generated" / abi / "backend.dill"
    output.parent.mkdir(parents=True, exist_ok=True)
    if output.exists():
        fail("refusing an existing renderer Kernel output")
    compiler_config = dart_root / ".dart_tool/package_config.json"
    renderer_config = renderer / ".dart_tool/package_config.json"
    compiler = dart_root / "pkg/vm/bin/gen_kernel.dart"
    platform_kernel = dart_root / row["out"] / "vm_platform.dill"
    inputs = {
        "compilerPackageConfig": file_identity(compiler_config),
        "rendererPackageConfig": file_identity(renderer_config),
        "sourceCompiler": file_identity(compiler),
        "sourceFrontend": file_identity(dart_root / "pkg/vm/lib/kernel_front_end.dart"),
        "platformKernel": file_identity(platform_kernel),
    }
    if inputs["rendererPackageConfig"] != host_inputs["rendererPackageConfig"]:
        fail("renderer package configuration changed after locked resolution")
    if inputs["compilerPackageConfig"]["sha256"] != identity["packageConfigSha256"]:
        fail("source compiler package configuration changed after source inspection")
    depfile = evidence / ("renderer-%s.d" % abi)
    command = [
        host_sdk / "bin/dart", "--packages=%s" % compiler_config, compiler,
        "--platform=%s" % platform_kernel, "--packages=%s" % renderer_config,
        "--target=vm", "--target-os=android", "--link-platform",
        "-Ddart.vm.product=true", "--depfile=%s" % depfile,
        "--output=%s" % output, renderer / "bin/render_snapshot.dart",
    ]
    report = {
        "schemaVersion": 1, "abi": abi, "dartRef": DART_REF,
        "noteCheckoutRef": identity["noteCheckoutRef"],
        "workflowRunId": os.environ.get("GITHUB_RUN_ID", ""),
        "workflowRunAttempt": os.environ.get("GITHUB_RUN_ATTEMPT", ""),
        "workflowJob": os.environ.get("GITHUB_JOB", ""),
        "command": [str(part) for part in command], "workingDirectory": str(renderer),
        "inputs": inputs, "hostInputsEvidence": "renderer-host-inputs.json",
        "kind": "renderer-kernel", "runtimeAcceptance": False, "consumerParity": False,
        "targetClaim": "VM JIT Kernel using the ABI build's platform input; target-os affects AOT transformations only; no Android execution proof",
    }
    report_path = evidence / ("renderer-kernel-%s.json" % abi)
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    run(command, renderer, evidence / "logs" / ("renderer-kernel-%s.log" % abi))
    for record in inputs.values():
        if file_identity(Path(record["path"])) != record:
            fail("compiler or platform input changed during renderer compilation")
    for relative, record in host_inputs["rendererInputs"].items():
        if file_identity(note_root / relative) != record:
            fail("renderer source or lock changed during compilation")
    host_records = [host_inputs["hostDart"], host_inputs["archiveRevisionMarker"]]
    host_records.extend(host_inputs["hostSnapshots"])
    if host_inputs["hostDartVm"] is not None:
        host_records.append(host_inputs["hostDartVm"])
    for record in host_records:
        if file_identity(Path(record["path"])) != record:
            fail("host Dart SDK input changed during compilation")
    for root, expected in ((dart_root, DART_REF), (note_root, identity["noteCheckoutRef"])):
        actual = subprocess.run(["git", "rev-parse", "HEAD"], cwd=str(root), env=clean_env(), capture_output=True, text=True)
        if actual.returncode or actual.stdout.strip() != expected:
            fail("source revision changed during renderer compilation: %s" % root)
    report["output"] = file_identity(output)
    report["depfile"] = file_identity(depfile)
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    return {"source": output, "output": output.relative_to(evidence).as_posix(),
            "kind": "renderer-kernel", "role": "application-jit-kernel", "abi": abi}


# ------------------------------------------------------ stageable backend payload


def stage(
    evidence: Path,
    abi: str,
    artifacts: list,
    identity: dict,
    unstaged: list,
) -> dict:
    """Copy built files into one stageable inventory with true kinds and hashes.

    Android runtime bytes are candidates for later use by both product preview
    and the Android extension. Host tools remain build-side diagnostics and
    must never enter either Android package. No consumer load is proven here.
    """
    stage_root = evidence / "stage"
    files = []
    for artifact in artifacts:
        source = artifact["source"]
        if not source.is_file() or source.stat().st_size == 0:
            fail("built artifact is missing or empty: %s" % source.name)
        target = stage_root / artifact["kind"] / source.name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)
        files.append(
            {
                "kind": artifact["kind"],
                "role": artifact["role"],
                "abi": artifact["abi"],
                "stagedPath": target.relative_to(evidence).as_posix(),
                "bytes": target.stat().st_size,
                "sha256": sha256(target),
                "sourceOutput": artifact["output"],
            }
        )
    files.sort(key=lambda item: item["stagedPath"])
    file_identity_log = {
        "schemaVersion": 1,
        "status": "feasibility-evidence",
        "abi": abi,
        "noteCheckoutRef": identity["noteCheckoutRef"],
        "githubSha": identity["githubSha"],
        "githubRef": identity["githubRef"],
        "githubEventName": identity["githubEventName"],
        "pullRequestHeadSha": identity["pullRequestHeadSha"],
        "workflowRunId": identity["workflowRunId"],
        "workflowRunAttempt": identity["workflowRunAttempt"],
        "workflowJob": identity["workflowJob"],
        "files": [
            {
                "path": item["stagedPath"],
                "kind": item["kind"],
                "abi": item["abi"],
                "bytes": item["bytes"],
                "sha256": item["sha256"],
            }
            for item in files
        ],
    }
    (evidence / ("staged-files-%s.json" % abi)).write_text(
        json.dumps(file_identity_log, indent=2) + "\n", encoding="utf-8"
    )
    print(json.dumps(file_identity_log, sort_keys=True))
    manifest = {
        "schemaVersion": 1,
        "status": "feasibility-evidence",
        "runtimeAcceptance": False,
        "consumerParity": False,
        "note": (
            "Android runtime candidates and separate host build-tool diagnostics. "
            "Host tools are not Android consumer payloads. No product or extension "
            "load, dependency closure or byte parity is proven by this file."
        ),
        "contractRef": NEXT_CONTRACT,
        "dartRef": identity["dartRef"],
        "noteCheckoutRef": identity["noteCheckoutRef"],
        "abi": abi,
        "files": files,
        "stagedFileIdentityEvidence": "staged-files-%s.json" % abi,
        "unstaged": unstaged,
        "rendererCompilationEvidence": "renderer-kernel-%s.json" % abi,
        "createdAt": elapsed(),
        "workflowRun": os.environ.get("GITHUB_RUN_ID", ""),
        "workflowRunAttempt": identity["workflowRunAttempt"],
        "workflowJob": identity["workflowJob"],
    }
    path = stage_root / ("provenance-%s.json" % abi)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    return manifest


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dart-root", type=Path, required=True)
    parser.add_argument("--host-sdk", type=Path, required=True)
    parser.add_argument("--evidence", type=Path, required=True)
    parser.add_argument("--arch", choices=sorted(ARCH_ROWS), required=True)
    args = parser.parse_args()

    dart_root = args.dart_root.resolve()
    host_sdk = args.host_sdk.resolve()
    evidence = args.evidence.resolve()
    require_hosted()
    evidence.mkdir(parents=True, exist_ok=True)
    row = ARCH_ROWS[args.arch]
    abi = row["abi"]

    identity = check_source(dart_root, evidence)
    host_inputs = prepare_renderer(host_sdk, evidence)
    print("Pinned Dart %s at %s" % (identity["dartVersion"], identity["dartRef"]))

    configure(dart_root, evidence, row["out"], args.arch)
    mapping = resolve_targets(dart_root, evidence, row["out"], abi, ANDROID_TARGETS)
    build(dart_root, evidence, args.arch, list(mapping.values()))

    artifacts = []
    records = []
    unstaged = []
    for index, label in enumerate(ANDROID_TARGETS):
        output = mapping[label]
        if label == VM_PLATFORM_TARGET:
            if output != VM_PLATFORM_GRAPH_OUTPUT:
                fail(
                    "unexpected GN graph output for %s: %s"
                    % (label, output)
                )
            unstaged.append(
                {
                    "label": label,
                    "output": output,
                    "kind": "gn-graph-target",
                    "targetKind": "action",
                    "staged": False,
                }
            )
            for concrete_output in VM_PLATFORM_CONCRETE_OUTPUTS:
                concrete_path = dart_root / row["out"] / concrete_output
                if not concrete_path.is_file() or concrete_path.stat().st_size == 0:
                    fail(
                        "GN action output was not produced: %s -> %s"
                        % (label, concrete_output)
                    )
                unstaged.append(
                    {
                        "label": label,
                        "output": concrete_output,
                        "kind": "kernel-platform-data",
                        "bytes": concrete_path.stat().st_size,
                        "sha256": sha256(concrete_path),
                        "staged": False,
                    }
                )
            continue
        path = dart_root / row["out"] / output
        if not path.is_file():
            fail("resolved output was not produced: %s -> %s" % (label, output))
        if path.suffix == ".dill":
            # Kernel platform data is a build input for the frontend, not a
            # stageable consumer payload on this pass. Its identity is retained.
            unstaged.append(
                {
                    "label": label,
                    "output": output,
                    "kind": "kernel-platform-data",
                    "bytes": path.stat().st_size,
                    "sha256": sha256(path),
                    "staged": False,
                }
            )
            continue
        elf = read_elf(path)
        elf["label"] = label
        elf["output"] = output
        elf["dynamic"] = read_dynamic(path, evidence, "%s-%d" % (abi, index))
        kind = "tool" if "gen_snapshot" in label else "runtime"
        if kind == "runtime":
            assert_alignment(elf, args.arch, "android runtime")
        else:
            if elf["machineId"] != EM_X86_64:
                fail(
                    "host generator %s e_machine is %d, expected EM_X86_64"
                    % (elf["path"], elf["machineId"])
                )
            if elf["type"] != "ET_DYN" or elf["entry"] == 0:
                fail(
                    "host generator %s is not a runnable host PIE"
                    % elf["path"]
                )
            if elf["dynamic"]["textRelocations"]:
                fail("host generator %s carries text relocations" % elf["path"])
        records.append(elf)
        artifacts.append(
            {
                "source": path,
                "output": output,
                "kind": "host-tool" if kind == "tool" else "android-runtime",
                "role": kind,
                "abi": "host" if kind == "tool" else abi,
            }
        )

    elf_report = {
        "schemaVersion": 1,
        "abi": abi,
        "dartRef": identity["dartRef"],
        "noteCheckoutRef": identity["noteCheckoutRef"],
        "workflowRunId": identity["workflowRunId"],
        "workflowRunAttempt": identity["workflowRunAttempt"],
        "workflowJob": identity["workflowJob"],
        "minimumPageAlignment": MIN_PAGE_ALIGNMENT,
        "sourceIntendedAlignment": SOURCE_INTENDED_ALIGNMENT,
        "artifacts": records,
        "unstaged": unstaged,
        "createdAt": elapsed(),
    }
    (evidence / ("elf-%s.json" % abi)).write_text(
        json.dumps(elf_report, indent=2) + "\n", encoding="utf-8"
    )

    artifacts.append(compile_renderer(dart_root, host_sdk, evidence, row, identity, host_inputs))
    manifest = stage(evidence, abi, artifacts, identity, unstaged)
    summary = {
        "schemaVersion": 1,
        "status": "feasibility-evidence",
        "dartRef": identity["dartRef"],
        "abi": abi,
        "stagedFiles": len(manifest["files"]),
        "stagedKinds": sorted({item["kind"] for item in manifest["files"]}),
        "unstagedKinds": sorted({item["kind"] for item in unstaged}),
        "runtimeAcceptance": False,
        "releaseAcceptance": False,
        "createdAt": elapsed(),
    }
    (evidence / ("summary-%s.json" % abi)).write_text(
        json.dumps(summary, indent=2) + "\n", encoding="utf-8"
    )
    print(json.dumps(summary, sort_keys=True))
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError) as error:
        print("FAIL: %s" % error, file=sys.stderr)
        raise SystemExit(1)

