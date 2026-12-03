#!/usr/bin/env python3
"""Build and inspect unsigned OHOS candidate packages on a hosted runner."""

from __future__ import annotations

import hashlib
import io
import json
import os
import platform
import queue
import re
import shutil
import signal
import subprocess
import sys
import threading
import time
import zipfile
from collections import deque
from pathlib import Path
from typing import Any

FLUTTER_REPOSITORY = "https://github.com/zhongdaiqi/flutter_flutter.git"
FLUTTER_TAG = "3.41.10-ohos-1.0.1"
FLUTTER_COMMIT = "adaf911c35c9136a7d18fc424d714c9ec7724e60"
ENGINE_REVISION = "42d3d75a56efe1a2e9902f52dc8006099c45d937"
CLT_TAG = "clt-26.0.0.851"
CLT_ASSET = "commandline-tools-linux-x64-26.0.0.851"
CLT_PARTS = {
    "part_aa": "58cf09ea8882785fba6f7156a6be426b27390ad113cc1506c86bd25616fdb805",
    "part_ab": "c454ffa7ebb318dbf70dff8b7a1281de565cec3751c5b498f40f7f9500872fe6",
}
CHECKOUT_ACTION = "3d3c42e5aac5ba805825da76410c181273ba90b1"

class PipelineError(RuntimeError):
    def __init__(self, message: str, capacity: bool = False):
        super().__init__(message)
        self.capacity = capacity


def matching_brace(text: str, start: int) -> int:
    if start < 0 or start >= len(text) or text[start] != "{":
        return -1
    depth = 0
    quote = ""
    escaped = False
    line_comment = False
    block_comment = False
    index = start
    while index < len(text):
        char = text[index]
        next_char = text[index + 1] if index + 1 < len(text) else ""
        if line_comment:
            if char == "\n":
                line_comment = False
        elif block_comment:
            if char == "*" and next_char == "/":
                block_comment = False
                index += 1
        elif quote:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == quote:
                quote = ""
        elif char == "/" and next_char == "/":
            line_comment = True
            index += 1
        elif char == "/" and next_char == "*":
            block_comment = True
            index += 1
        elif char in ('"', "'"):
            quote = char
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return index
        index += 1
    return -1


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def disk_usage() -> dict[str, int]:
    usage = shutil.disk_usage("/")
    return {"free_bytes": usage.free, "total_bytes": usage.total}


def write_json(path: Path, value: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def write_json_atomic(path: Path, value: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(f".{path.name}.tmp")
    try:
        temporary.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def copy_file_atomic(source: Path, target: Path, expected_sha256: str | None = None) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    temporary = target.with_name(f".{target.name}.tmp")
    try:
        shutil.copy2(source, temporary)
        if expected_sha256 and sha256(temporary) != expected_sha256:
            raise PipelineError(f"staged file checksum did not match verified source: {target.name}")
        os.replace(temporary, target)
    finally:
        temporary.unlink(missing_ok=True)


def env_value(name: str) -> str:
    return os.environ.get(name, "").strip()


class OhosPipeline:
    def __init__(self) -> None:
        self.root = Path.cwd().resolve()
        self.runner_temp = Path(os.environ.get("RUNNER_TEMP", "/tmp")).resolve()
        self.note_ref = env_value("NOTE_REF")
        self.core_ref = env_value("CORE_REF")
        self.flutter_ref = env_value("FLUTTER_REF")
        self.flutter_version = env_value("FLUTTER_VERSION")
        self.engine_revision = env_value("ENGINE_REVISION")
        self.architecture = env_value("ARCHITECTURE")
        self.abi = {"ohos-arm64": "arm64-v8a", "ohos-x64": "x86_64"}.get(self.architecture, "")
        self.dist = self.root / "dist" / "ohos"
        self.diagnostics = self.dist / "diagnostics"
        self.candidate_stage = self.dist / "candidate-artifact"
        self.logs = self.diagnostics / "logs"
        self.disk_before = 0
        self.disk_after_cleanup = 0
        self.disk_after_build = 0
        self.cleanup_removed: list[dict[str, Any]] = []
        self.cleanup_errors: list[str] = []
        self.errors: list[str] = []
        self.phase = "input validation"
        self.hap_info: dict[str, Any] | None = None
        self.hap_candidate_file_staged = False
        self.hap_candidate_staged = False
        self.app_info: dict[str, Any] | None = None
        self.app_pack_file_staged = False
        self.app_pack_staged = False
        self.app_blocker = ""
        self.native_verification: dict[str, Any] | None = None
        self.hap_path = self.dist / f"qflistudio-note-ohos-{self.architecture}-{self.note_ref}.hap"
        self.provenance_path = self.dist / f"qflistudio-note-ohos-{self.architecture}-{self.note_ref}.json"
        self.app_pack_path: Path | None = None
        self.flutter_dir = self.runner_temp / "qflistudio-note-flutter-ohos"
        self.sdk_root = self.runner_temp / "qflistudio-note-ohos-cli"
        self.outputs: dict[str, str] = {}

    def sanitized(self, text: str) -> str:
        value = text.replace(str(self.root), "$GITHUB_WORKSPACE")
        value = value.replace(str(self.runner_temp), "$RUNNER_TEMP")
        return value.replace("\r", "")

    def run(self, name: str, args: list[str], cwd: Path | None = None,
            env: dict[str, str] | None = None, timeout: int | None = None) -> tuple[int, str]:
        log_path = self.logs / name
        log_path.parent.mkdir(parents=True, exist_ok=True)
        tail: deque[str] = deque(maxlen=50)
        child_env = os.environ.copy()
        if env:
            child_env.update(env)
        with log_path.open("w", encoding="utf-8", errors="replace") as log:
            log.write("$ " + self.sanitized(" ".join(args)) + "\n")
            log.flush()
            try:
                process = subprocess.Popen(
                    args, cwd=str(cwd or self.root), env=child_env,
                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                    text=True, encoding="utf-8", errors="replace", bufsize=1,
                    start_new_session=True,
                )
            except OSError as error:
                message = self.sanitized(str(error))
                log.write(message + "\n")
                return 127, message
            assert process.stdout is not None
            lines: queue.Queue[str | None] = queue.Queue()

            def drain_stdout() -> None:
                try:
                    for stdout_line in process.stdout:
                        lines.put(stdout_line)
                finally:
                    lines.put(None)

            reader = threading.Thread(target=drain_stdout, daemon=True)
            reader.start()
            deadline = time.monotonic() + timeout if timeout is not None else None
            output_closed = False
            timed_out = False
            while not output_closed or process.poll() is None:
                if deadline is not None and time.monotonic() >= deadline:
                    timed_out = True
                    try:
                        os.killpg(process.pid, signal.SIGKILL)
                    except OSError:
                        process.kill()
                    break
                try:
                    item = lines.get(timeout=0.1)
                except queue.Empty:
                    continue
                if item is None:
                    output_closed = True
                    continue
                safe_line = self.sanitized(item.rstrip("\n"))
                log.write(safe_line + "\n")
                print(safe_line, flush=True)
                tail.append(safe_line)
            if timed_out:
                process.kill()
                tail.append("command timed out")
                log.write("command timed out\n")
            try:
                code = process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                code = process.wait()
            reader.join(timeout=2)
            if timed_out:
                code = 124
        return code, "\n".join(tail)

    def validate_runner(self) -> None:
        if env_value("GITHUB_ACTIONS").lower() != "true":
            raise PipelineError("OHOS candidate builds are restricted to GitHub Actions")
        if env_value("RUNNER_ENVIRONMENT") != "github-hosted":
            raise PipelineError("OHOS candidate builds require a GitHub-hosted runner; self-hosted runners are unsupported")
        if env_value("RUNNER_OS") != "Linux" or platform.system() != "Linux":
            raise PipelineError("OHOS candidate builds require the ubuntu-24.04 Linux GitHub-hosted runner")
        workspace = Path(os.environ.get("GITHUB_WORKSPACE", "")).resolve()
        if not workspace or workspace != self.root.parent.parent.resolve():
            raise PipelineError("Note checkout is not under the expected GitHub workspace sibling layout")

    def validate_inputs(self) -> None:
        self.validate_runner()
        for key, value in (("note_ref", self.note_ref), ("core_ref", self.core_ref), ("flutter_ref", self.flutter_ref)):
            if not re.fullmatch(r"[0-9a-f]{40}", value):
                raise PipelineError(f"{key} must be a full lowercase 40-character commit SHA")
        if self.flutter_ref != FLUTTER_COMMIT or self.flutter_version != FLUTTER_TAG:
            raise PipelineError("unverified OHOS Flutter input: update the pinned fork commit and release tag together after review")
        if not re.fullmatch(r"[0-9a-f]{40}", self.engine_revision) or self.engine_revision != ENGINE_REVISION:
            raise PipelineError("engine_revision does not match the pinned fork bin/internal/engine.version")
        if not self.abi:
            raise PipelineError("architecture must be ohos-arm64 or ohos-x64")
        if self.root.name != "qflistudio-note":
            raise PipelineError("Note checkout is not at the required qflistudio-note sibling path")

    def verify_checkouts(self) -> None:
        core = self.root.parent / "qflistudio-core"
        for label, path, expected in (("Note", self.root, self.note_ref), ("core", core, self.core_ref)):
            if not path.is_dir():
                raise PipelineError(f"{label} checkout is missing at its required sibling path")
            code, output = self.run(f"{label.lower()}-revision.log", ["git", "rev-parse", "HEAD"], path)
            if code != 0 or output.strip().splitlines()[-1] != expected:
                raise PipelineError(f"{label} checkout HEAD does not equal its requested immutable SHA")

    def capture_source_manifest(self) -> None:
        source_paths = [
            "pubspec.yaml", "pubspec.lock", "ohos/build-profile.json5",
            "ohos/entry/src/main/module.json5", "ohos/entry/build-profile.json5",
            "ohos/entry/oh-package.json5", "ohos/oh-package.json5",
            "ohos/hvigorfile.ts", "ohos/hvigorconfig.ts", "ohos/hvigor/hvigor-config.json5",
        ]
        files: dict[str, str] = {}
        for relative in source_paths:
            path = self.root / relative
            if path.is_file():
                files[relative.replace("\\", "/")] = sha256(path)
        write_json(self.diagnostics / "audit-input-manifest.json", {
            "schemaVersion": 1,
            "noteRef": self.note_ref,
            "coreRef": self.core_ref,
            "flutterRef": self.flutter_ref,
            "engineRevision": self.engine_revision,
            "architecture": self.architecture,
            "sourceSha256": files,
            "localIgnoredNativeInputsRemovedBeforeBuild": True,
        })

    def cleanup_runner_tools(self) -> None:
        self.disk_before = disk_usage()["free_bytes"]
        candidates = [
            Path("/usr/local/lib/android/sdk"),
            Path("/usr/share/dotnet"),
            Path("/opt/ghc"),
            Path("/usr/local/share/boost"),
            Path("/usr/local/.ghcup"),
        ]
        approved = {str(path) for path in candidates}
        for path in candidates:
            label = path.name
            try:
                if str(path) not in approved or path.is_symlink():
                    self.cleanup_errors.append(f"refused unapproved or symlink cleanup target: {label}")
                    continue
                if not path.exists():
                    continue
                resolved = path.resolve(strict=True)
                if str(resolved) != str(path) or not any(str(resolved).startswith(prefix) for prefix in ("/usr/local/lib/", "/usr/share/", "/opt/", "/usr/local/share/", "/usr/local/.")):
                    self.cleanup_errors.append(f"refused cleanup target outside approved runner tool roots: {label}")
                    continue
                before = sum(item.stat().st_size for item in path.rglob("*") if item.is_file())
                result = subprocess.run(["sudo", "-n", "rm", "-rf", "--", str(path)], capture_output=True, text=True, timeout=300, check=False)
                if result.returncode != 0 or path.exists():
                    self.cleanup_errors.append(f"could not remove unused runner tool {label} (exit {result.returncode})")
                    continue
                self.cleanup_removed.append({"tool": label, "freed_estimate_bytes": before})
            except (OSError, subprocess.SubprocessError) as error:
                self.cleanup_errors.append(f"cleanup of runner tool {label} failed: {type(error).__name__}")
        self.disk_after_cleanup = disk_usage()["free_bytes"]
        write_json(self.diagnostics / "runner-disk-telemetry.json", {
            "before_cleanup": disk_usage_record(self.disk_before),
            "after_cleanup": disk_usage_record(self.disk_after_cleanup),
            "after_build": None,
            "removed_unused_preinstalled_tools": self.cleanup_removed,
            "cleanup_errors": self.cleanup_errors,
            "cleanup_scope": "known unused tools on this disposable GitHub-hosted runner only",
            "harmonyOsRecommendedDiskBytes": 100 * 1024**3,
            "claimsRecommendedCapacity": False,
        })
        if self.cleanup_errors:
            raise PipelineError("GitHub-hosted runner cleanup incomplete: " + "; ".join(self.cleanup_errors))
        free_after = self.disk_after_cleanup
        if free_after < 2 * 1024**3:
            raise PipelineError(f"OHOS hosted-runner capacity blocker: only {free_after} free bytes remain after cleanup; see runner-disk-telemetry.json", capacity=True)

    def write_environment(self, filename: str, sdk: dict[str, Any] | None = None) -> None:
        record: dict[str, Any] = {
            "schemaVersion": 1,
            "runnerOS": platform.system(),
            "runnerArchitecture": platform.machine(),
            "pythonVersion": platform.python_version(),
            "nodeVersion": command_version(["node", "--version"]),
            "javaVersion": command_version(["java", "-version"]),
            "architecture": self.architecture,
            "noteRef": self.note_ref,
            "coreRef": self.core_ref,
            "flutterRef": self.flutter_ref,
            "flutterVersion": self.flutter_version,
            "engineRevision": self.engine_revision,
            "runnerDisk": disk_usage(),
        }
        if sdk:
            record["ohosSdk"] = sdk
        write_json(self.diagnostics / filename, record)

    def download_sdk(self, base_env: dict[str, str]) -> dict[str, Any]:
        self.phase = "pinned HarmonyOS command-line SDK setup"
        work = self.runner_temp / "qflistudio-note-ohos-sdk-download"
        work.mkdir(parents=True, exist_ok=True)
        base = f"https://github.com/zhongdaiqi/command-line-tools-for-hmos/releases/download/{CLT_TAG}/{CLT_ASSET}"
        parts: list[Path] = []
        for part, expected in CLT_PARTS.items():
            target = work / part
            code, tail = self.run(f"sdk-download-{part}.log", [
                "curl", "--fail", "--location", "--retry", "3", "--retry-all-errors",
                "--silent", "--show-error", "--output", str(target), f"{base}.{part}",
            ], env=base_env, timeout=1800)
            if code != 0:
                raise self.command_error("HarmonyOS command-line tools download", code, tail)
            actual = sha256(target)
            if actual != expected:
                raise PipelineError(f"HarmonyOS command-line tools {part} SHA-256 did not match the pinned release digest")
            parts.append(target)
        archive = work / "command-line-tools.zip"
        with archive.open("wb") as output:
            for part in parts:
                with part.open("rb") as source:
                    shutil.copyfileobj(source, output, 1024 * 1024)
        for part in parts:
            part.unlink()
        extract = work / "extract"
        extract.mkdir(exist_ok=True)
        code, tail = self.run("sdk-extract.log", ["unzip", "-q", str(archive), "-d", str(extract)], env=base_env, timeout=2400)
        if code != 0:
            capacity = self.is_capacity_failure(tail)
            shutil.rmtree(extract, ignore_errors=True)
            archive.unlink(missing_ok=True)
            raise PipelineError(self.failure_text("HarmonyOS command-line tools extraction", code, tail, capacity), capacity)
        archive.unlink(missing_ok=True)
        source_root = extract / "command-line-tools"
        if not source_root.is_dir():
            raise PipelineError("pinned HarmonyOS command-line tools archive did not contain command-line-tools/")
        shutil.rmtree(self.sdk_root, ignore_errors=True)
        source_root.rename(self.sdk_root)
        shutil.rmtree(extract, ignore_errors=True)
        shutil.rmtree(work, ignore_errors=True)

        sdk_metadata_path = self.sdk_root / "sdk" / "default" / "sdk-pkg.json"
        if not sdk_metadata_path.is_file():
            raise PipelineError("pinned HarmonyOS SDK is missing sdk/default/sdk-pkg.json")
        metadata = json.loads(sdk_metadata_path.read_text(encoding="utf-8"))
        data = metadata.get("data", {})
        sdk_info = {"apiVersion": str(data.get("apiVersion", "")), "platformVersion": str(data.get("platformVersion", ""))}
        if sdk_info != {"apiVersion": "26", "platformVersion": "26.0.0"}:
            raise PipelineError("pinned command-line tools did not provide the expected SDK API 26 / platform 26.0.0")
        for executable in (self.sdk_root / "bin" / "hvigorw", self.sdk_root / "bin" / "ohpm"):
            if not executable.is_file():
                raise PipelineError("pinned command-line tools are missing Hvigor or OHPM")
        return sdk_info

    def install_flutter(self, base_env: dict[str, str]) -> None:
        self.phase = "pinned OHOS Flutter setup"
        shutil.rmtree(self.flutter_dir, ignore_errors=True)
        code, tail = self.run("flutter-checkout.log", [
            "git", "clone", "--depth", "1", "--branch", self.flutter_version,
            FLUTTER_REPOSITORY, str(self.flutter_dir),
        ], env=base_env, timeout=1800)
        if code != 0:
            capacity = self.is_capacity_failure(tail)
            raise PipelineError(self.failure_text("pinned OHOS Flutter checkout", code, tail, capacity), capacity)
        code, output = self.run("flutter-revision.log", ["git", "rev-parse", "HEAD"], self.flutter_dir, base_env)
        if code != 0 or output.strip().splitlines()[-1] != self.flutter_ref:
            raise PipelineError("OHOS Flutter release tag did not resolve to the requested immutable commit")
        engine_file = self.flutter_dir / "bin" / "internal" / "engine.version"
        actual_engine = engine_file.read_text(encoding="utf-8").strip() if engine_file.is_file() else ""
        if actual_engine != self.engine_revision:
            raise PipelineError("OHOS Flutter bin/internal/engine.version did not match engine_revision")

    def make_build_environment(self) -> dict[str, str]:
        env = os.environ.copy()
        java_home = env.get("JAVA_HOME", "")
        node_home = env.get("RUNNER_TEMP", "/tmp")
        flutter_bin = self.flutter_dir / "bin"
        clt_bin = self.sdk_root / "bin"
        sdk_node = self.sdk_root / "tool" / "node" / "bin"
        env.update({
            "OHOS_HOME": str(self.sdk_root),
            "OHOS_SDK_HOME": str(self.sdk_root / "sdk"),
            "HOS_SDK_HOME": str(self.sdk_root / "sdk"),
            "DEVECO_SDK_HOME": str(self.sdk_root / "sdk"),
            "DEVECO_NODE_HOME": str(self.sdk_root / "tool" / "node"),
            "OHOS_NDK_HOME": str(self.sdk_root / "sdk" / "default" / "openharmony"),
            "FLUTTER_SUPPRESS_ANALYTICS": "true",
            "PUB_ENVIRONMENT": "github-actions:ohos-candidate",
            "PATH": os.pathsep.join([str(flutter_bin), str(clt_bin), str(sdk_node), java_home + "/bin" if java_home else "", env.get("PATH", "")]),
        })
        return env

    def set_compile_sdk_runner_only(self) -> None:
        profile = self.root / "ohos" / "build-profile.json5"
        if not profile.is_file():
            raise PipelineError("public OHOS build profile is missing")
        text = profile.read_text(encoding="utf-8")
        if re.search(r"[\"']signingConfig[\"']\s*:", text):
            raise PipelineError("public OHOS profile still has a signingConfig reference; refusing an unsigned build")
        if re.search(r"[\"']signingConfigs[\"']\s*:\s*\[\s*\{", text):
            raise PipelineError("public OHOS profile still contains signing material configuration")
        existing = re.findall(r"[\"']compileSdkVersion[\"']\s*:\s*[\"']([^\"']+)", text)
        if any(value != "26.0.0" for value in existing):
            raise PipelineError("OHOS profile compileSdkVersion conflicts with the pinned API 26 toolchain")
        products = re.search(r"[\"']products[\"']\s*:\s*\[", text)
        if products is None:
            raise PipelineError("OHOS profile has no products array for runner-only compile SDK configuration")
        start = text.find("{", products.end())
        end = matching_brace(text, start) if start >= 0 else -1
        if end < 0:
            raise PipelineError("OHOS profile default product object is malformed")
        product = text[start:end + 1]
        if re.search(r"[\"']name[\"']\s*:\s*[\"']default[\"']", product) is None:
            raise PipelineError("OHOS profile first product is not the expected default product")
        product_compile = re.findall(r"[\"']compileSdkVersion[\"']\s*:\s*[\"']([^\"']+)", product)
        if product_compile:
            if len(product_compile) != 1:
                raise PipelineError("OHOS default product has duplicate compileSdkVersion fields")
            return
        name = re.search(r"([\"']name[\"']\s*:\s*[\"']default[\"']\s*,)", product)
        if name is None:
            raise PipelineError("OHOS default product lacks its name field")
        updated = product[:name.end()] + '\n        "compileSdkVersion": "26.0.0",' + product[name.end():]
        profile.write_text(text[:start] + updated + text[end + 1:], encoding="utf-8")

    def clear_generated_inputs(self) -> None:
        self.phase = "remove ignored OHOS native inputs"
        generated = [
            self.root / "ohos" / "entry" / "libs",
            self.root / "ohos" / "entry" / "src" / "main" / "resources" / "rawfile" / "flutter_assets",
            self.root / "ohos" / "har",
            self.root / "build",
        ]
        ohos_root = self.root / "ohos"
        generated.extend(path for path in ohos_root.rglob("build") if path.is_dir())
        seen: set[Path] = set()
        for path in generated:
            resolved = path.absolute()
            if resolved in seen:
                continue
            seen.add(resolved)
            if not path.is_relative_to(ohos_root) and path != self.root / "build":
                raise PipelineError(f"refusing generated-input cleanup outside owned build roots: {path.name}")
            if path.is_symlink():
                raise PipelineError(f"refusing generated-input cleanup through symlink: {path.name}")
            if path.is_dir():
                shutil.rmtree(path)
            elif path.is_file():
                path.unlink()
        for path in generated:
            if path.exists():
                raise PipelineError(f"ignored generated native input remained after cleanup: {path.name}")

    def command_error(self, label: str, code: int, tail: str) -> PipelineError:
        capacity = self.is_capacity_failure(tail)
        return PipelineError(self.failure_text(label, code, tail, capacity), capacity)

    def is_capacity_failure(self, text: str) -> bool:
        lowered = text.lower()
        try:
            low_space = disk_usage()["free_bytes"] < 1024**3
        except OSError:
            low_space = False
        return low_space or any(term in lowered for term in ("no space left", "enospc", "not enough space", "disk quota exceeded"))

    def failure_text(self, label: str, code: int, tail: str, capacity: bool) -> str:
        if capacity:
            return f"OHOS hosted-runner capacity blocker during {label} (exit {code}); see diagnostics/logs"
        excerpt = " ".join(tail.split())[-420:]
        return f"{label} failed (exit {code}); see diagnostics/logs" + (f": {excerpt}" if excerpt else "")

    def check_core_integration(self, command: str, phase: str = "pub") -> None:
        code, tail = self.run(f"core-{command}-{phase}.log", [
            sys.executable, str(self.root / "tool/ci/prepare_core.py"), command,
            "--flavor", "ohos", "--sdk-root", str(self.flutter_dir),
            "--sdk-revision", self.flutter_ref, "--core-ref", self.core_ref,
            "--evidence", str(self.diagnostics), "--phase", phase,
        ], env=self.make_build_environment(), timeout=360)
        if code != 0:
            raise self.command_error("OHOS core preparation/package identity", code, tail)

    def capture_libapp_diagnostics(self, boundary: str, env: dict[str, str] | None = None) -> None:
        try:
            self.capture_libapp_stages(boundary)
            if env is not None:
                self.capture_libapp_tools(env)
        except (OSError, ValueError, OverflowError) as error:
            # Retain a diagnostic failure without hiding a build or checksum failure.
            message = f"libapp diagnostics failed at {boundary}: {type(error).__name__}"
            self.errors.append(message)
            print(f"::error::{message}", flush=True)

    def capture_libapp_stages(self, boundary: str) -> None:
        # These are observations, not alternate verifier inputs or inferred transforms.
        intermediates = self.root / "ohos/entry/build/default/intermediates"
        paths = [
            self.root / f"build/ohos/intermediates/flutter/defaultRelease/{self.abi}/app.so",
            self.root / f"ohos/entry/libs/{self.abi}/libapp.so",
            self.root / f"build/native_assets/ohos/libs/{self.abi}/libapp.so",
            self.root / "build/ohos/hap/entry-default-unsigned.hap",
            self.root / "ohos/entry/build/default/outputs/default/entry-default-unsigned.hap",
            *(intermediates / stage / "default" / self.abi / "libapp.so"
              for stage in ("libs", "merged_native_libs", "stripped_native_libs")),
        ]
        # Unverified packaging-path hints are probed only if they exist.
        # Hash observations cannot change expected_native or establish the writer.
        scan: dict[str, Any] = {"entryLimit": 64, "truncated": False}
        dart_build = self.root / ".dart_tool/flutter_build"
        try:
            if dart_build.is_dir() and not dart_build.is_symlink() and not dart_build.parent.is_symlink():
                with os.scandir(dart_build) as entries:
                    for index, entry in enumerate(entries):
                        if index >= scan["entryLimit"]:
                            scan["truncated"] = True
                            break
                        if entry.is_dir(follow_symlinks=False) and re.fullmatch(r"[0-9a-f]{32,64}", entry.name):
                            paths.append(Path(entry.path) / self.abi / "app.so")
        except OSError as error:
            scan["errorType"] = type(error).__name__
        files = []
        remaining = 256 * 1024 * 1024
        for path in paths[:32]:
            record = diagnostic_file(self.root, path, min(128 * 1024 * 1024, remaining))
            if "sha256" in record:
                remaining -= record["sizeBytes"]
            files.append(record)
        evidence = {
            "schemaVersion": 1, "boundary": boundary, "observedAtUnixNs": time.time_ns(),
            "requestedABI": self.abi, "files": files, "dartBuildScan": scan,
            "fileLimit": 32, "pathListTruncated": len(paths) > 32,
            "hashedByteLimit": 256 * 1024 * 1024,
            "meaning": "boundary observations only; mtimes do not identify a writer or prove a transform",
        }
        write_json(self.diagnostics / f"libapp-stages-{boundary}.json", evidence)
        print("OHOS libapp stage evidence: " + json.dumps(evidence, sort_keys=True, separators=(",", ":")), flush=True)

    def capture_libapp_tools(self, env: dict[str, str]) -> None:
        files = []
        sources = [
            (self.root, "tool/ci/ohos_pipeline.py"),
            (self.root, "ohos/hvigorfile.ts"), (self.root, "ohos/hvigorconfig.ts"),
            (self.root, "ohos/entry/hvigorfile.ts"), (self.root, "ohos/entry/build-profile.json5"),
            (self.root, "ohos/hvigor/hvigor-config.json5"), (self.root, "ohos/package.json"),
            (self.flutter_dir, "packages/flutter_tools/hvigor/src/plugin/flutter-hvigor-plugin.ts"),
            (self.flutter_dir, "packages/flutter_tools/lib/src/ohos/hvigor.dart"),
            (self.flutter_dir, "packages/flutter_tools/lib/src/ohos/hvigor_utils.dart"),
            (self.flutter_dir, "packages/flutter_tools/lib/src/build_system/targets/ohos.dart"),
            (self.flutter_dir, "packages/flutter_tools/lib/src/base/build.dart"),
            (self.flutter_dir, "packages/flutter_tools/lib/src/base/process.dart"),
            (self.flutter_dir, "bin/internal/engine.version"),
        ]
        # Exact CLT layout probes. Missing paths remain missing, never a cache-wide search.
        for directory in ("tool/hvigor/hvigor-ohos-plugin", "tool/hvigor/node_modules/@ohos/hvigor-ohos-plugin"):
            for name in ("package.json", "src/tasks/worker/native-strip.js"):
                sources.append((self.sdk_root, f"{directory}/{name}"))
        for root, name in sources:
            record = diagnostic_file(root, root / name, 4 * 1024 * 1024)
            record["root"] = self.sanitized(str(root))
            if name.endswith("package.json") and "sha256" in record:
                try:
                    package = json.loads((root / name).read_text(encoding="utf-8"))
                    record["packageName"] = package.get("name")
                    record["packageVersion"] = package.get("version")
                except (OSError, ValueError, AttributeError) as error:
                    record["packageErrorType"] = type(error).__name__
            if name.endswith("native-strip.js") and "sha256" in record:
                with (root / name).open("rb") as source:
                    record["sourcePrefix"] = self.sanitized(source.read(4096).decode("utf-8", errors="replace"))
                record["sourcePrefixLimitBytes"] = 4096
            files.append(record)
        executables = []
        for name in ("flutter", "dart", "hvigorw", "ohpm", "node", "java"):
            found = shutil.which(name, path=env.get("PATH", ""))
            record = {"name": name, "invokedPath": self.sanitized(found) if found else None,
                      "path": self.sanitized(str(Path(found).resolve())) if found else None}
            if found and Path(found).is_file():
                record["sizeBytes"] = Path(found).stat().st_size
                if record["sizeBytes"] <= 32 * 1024 * 1024:
                    record["sha256"] = sha256(Path(found))
                else:
                    record["hashStatus"] = "32-MiB-executable-limit-not-read"
                if name == "hvigorw":
                    with Path(found).open("rb") as source:
                        prefix = source.read(4096)
                    record["wrapperPrefixLimitBytes"] = 4096
                    record["wrapperPrefixTruncated"] = record["sizeBytes"] > len(prefix)
                    record["wrapperPrefix"] = (self.sanitized(prefix.decode("utf-8", errors="replace"))
                                               if b"\0" not in prefix else "not a text wrapper")
            executables.append(record)
        evidence = {
            "schemaVersion": 1, "flutterRef": self.flutter_ref, "engineRevision": self.engine_revision,
            "cltTag": CLT_TAG, "executables": executables, "files": files,
            "versionLogs": ["logs/hvigor-version.log", "logs/ohpm-version.log"],
            "sourcePerFileLimitBytes": 4 * 1024 * 1024,
            "executablePerFileLimitBytes": 32 * 1024 * 1024,
        }
        write_json(self.diagnostics / "libapp-tool-identity.json", evidence)
        print("OHOS libapp tool evidence: " + json.dumps(evidence, sort_keys=True, separators=(",", ":")), flush=True)

    def prepare_and_build_hap(self, sdk_info: dict[str, Any]) -> None:
        self.phase = "OHOS hosted toolchain preparation"
        self.check_core_integration("prepare")
        env = self.make_build_environment()
        ets_loader = next((path for path in self.sdk_root.rglob("ets-loader") if path.is_dir() and (path / "node_modules" / "typescript").is_dir() and (path / "node_modules" / "json5").is_dir()), None)
        if ets_loader is None:
            raise PipelineError("pinned HarmonyOS command-line SDK is missing its ETS loader TypeScript/json5 modules; native bridge verifier cannot run SDK-backed")
        env["OHOS_ETS_LOADER"] = str(ets_loader)
        code, tail = self.run("native-document-bridge-verification.log", ["node", "tool/verify_native_document_bridges.cjs"], env=env, timeout=600)
        native_record = {
            "schemaVersion": 1,
            "status": "passed" if code == 0 else "failed",
            "runnerOS": "ubuntu-24.04",
            "ohosSdkApiVersion": sdk_info.get("apiVersion"),
            "ohosSdkPlatformVersion": sdk_info.get("platformVersion"),
            "etsLoaderProvided": True,
            "etsLoaderPath": relative(self.runner_temp, ets_loader),
            "verifier": "tool/verify_native_document_bridges.cjs",
            "log": "logs/native-document-bridge-verification.log",
            "summary": tail,
        }
        self.native_verification = native_record
        write_json(self.diagnostics / "native-document-bridge-verification.json", native_record)
        if code != 0:
            raise PipelineError("SDK-backed OHOS native document bridge verification failed; see diagnostics/native-document-bridge-verification.json")
        self.write_environment("build-environment-after.json", sdk_info)
        for name, args in (
            ("ohpm-version.log", ["ohpm", "--version"]),
            ("hvigor-version.log", ["hvigorw", "-v"]),
            ("flutter-config.log", ["flutter", "config", "--enable-ohos"]),
        ):
            # The first Flutter CLI call may build the tool and resolve its own dependencies.
            timeout = 1800 if name == "flutter-config.log" else 120
            code, tail = self.run(name, args, env=env, timeout=timeout)
            if code != 0:
                raise self.command_error(name.replace(".log", ""), code, tail)
        self.set_compile_sdk_runner_only()
        self.clear_generated_inputs()
        code, tail = self.run("flutter-precache.log", ["flutter", "precache", "--ohos"], env=env, timeout=2400)
        if code != 0:
            raise self.command_error("OHOS Flutter engine artifact preparation", code, tail)
        code, tail = self.run("flutter-pub-get.log", ["flutter", "pub", "get"], env=env, timeout=1800)
        if code != 0:
            raise self.command_error("Flutter dependency resolution", code, tail)
        self.check_core_integration("verify")
        self.phase = "HAP build"
        build_mode = "release"
        self.capture_libapp_diagnostics("before-hap-build")
        code, tail = self.run("hap-build.log", [
            "flutter", "--verbose", "build", "hap", f"--{build_mode}", "--no-codesign",
            "--target-platform", self.architecture,
        ], env=env, timeout=5400)
        self.capture_libapp_diagnostics("after-hap-build", env)
        if code != 0:
            raise self.command_error("unsigned OHOS HAP build", code, tail)
        self.check_core_integration("verify", "hap")
        self.capture_libapp_diagnostics("after-core-hap-verify")
        native_input = self.root / "ohos" / "entry" / "libs" / self.abi / "libapp.so"
        if not native_input.is_file() or native_input.stat().st_size == 0:
            raise PipelineError(f"HAP build did not regenerate the required native libapp.so for {self.architecture}")
        # Hvigor packages this independent post-strip stage, not the module input.
        # clear_generated_inputs removes the entry build tree before this build.
        packaged_native_input = (self.root / "ohos/entry/build/default/intermediates"
                                 / "stripped_native_libs/default" / self.abi / "libapp.so")
        if any(path.is_symlink() for path in (packaged_native_input, *packaged_native_input.parents)):
            raise PipelineError("OHOS packaging-stage libapp input or ancestor is a symlink")
        if not packaged_native_input.is_file() or packaged_native_input.stat().st_size == 0:
            raise PipelineError(f"HAP build did not regenerate the exact packaging-stage libapp.so for {self.abi}")
        packaged_native_evidence = {
            "relativePath": relative(self.root, packaged_native_input),
            "sizeBytes": packaged_native_input.stat().st_size,
            "sha256": sha256(packaged_native_input),
            "role": "independent Hvigor packaging-stage input; never extracted from HAP",
        }
        # The pinned TypeScript Hvigor plugin consumes split SDK HARs in place.
        # Only buildHar copies them into a project; buildHap does not do so.
        runtime_cache = self.flutter_dir / "bin" / "cache" / "artifacts" / "engine" / f"{self.architecture}-{build_mode}"
        runtime_inputs: list[dict[str, Any]] = []
        for name in (f"flutter_embedding_{build_mode}.har", f"{self.abi.replace('-', '_')}_{build_mode}.har"):
            runtime_har = runtime_cache / name
            if not runtime_har.is_file() or runtime_har.stat().st_size == 0:
                raise PipelineError(f"Pinned Flutter SDK runtime HAR input is missing or empty: {name}")
            runtime_inputs.append({
                "sdkRelativePath": relative(self.flutter_dir, runtime_har),
                "sha256": sha256(runtime_har),
                "bytes": runtime_har.stat().st_size,
                "role": "SDK build input; retained as metadata only",
            })
        write_json(self.diagnostics / "flutter-runtime-inputs.json", {
            "flutterRef": self.flutter_ref,
            "engineRevision": self.engine_revision,
            "architecture": self.architecture,
            "buildMode": build_mode,
            "files": runtime_inputs,
        })
        hap_candidates = sorted(path for path in (self.root / "ohos").glob("**/build/**/outputs/**/*.hap") if path.is_file())
        if len(hap_candidates) != 1:
            raise PipelineError(f"HAP build must emit exactly one real HAP; found {len(hap_candidates)}")
        write_hap_libapp_diagnostics(
            self.diagnostics / "hap-libapp-checksum.json",
            self.root,
            hap_candidates[0],
            self.abi,
            native_input,
            packaged_native_evidence,
        )
        self.hap_info = verify_hap(hap_candidates[0], self.abi, packaged_native_input)
        expected_hap_sha256 = self.hap_info["sha256"]
        self.dist.mkdir(parents=True, exist_ok=True)
        shutil.copy2(hap_candidates[0], self.hap_path)
        if sha256(self.hap_path) != expected_hap_sha256:
            raise PipelineError("copied HAP checksum differs from the verified build output")
        self.hap_info["sourceOutput"] = relative(self.root, hap_candidates[0])
        self.hap_info["path"] = relative(self.root, self.hap_path)
        self.hap_info["flutterNativeLibrarySha256"] = sha256(native_input)
        self.hap_info["flutterNativeLibraryPath"] = relative(self.root, native_input)
        self.hap_info["packagedNativeLibrary"] = packaged_native_evidence
        self.hap_info["flutterRuntimeInputs"] = runtime_inputs
        self.stage_verified_hap()

    def stage_verified_hap(self, finalized: bool = False) -> None:
        if not self.hap_info:
            return

        if not self.hap_candidate_file_staged:
            if finalized:
                return
            self.candidate_stage.mkdir(parents=True, exist_ok=True)
            candidate_hap = self.candidate_stage / self.hap_path.name
            copy_file_atomic(self.hap_path, candidate_hap, self.hap_info["sha256"])
            self.hap_candidate_file_staged = True

        if finalized and self.app_info and self.app_pack_path and not self.app_pack_file_staged:
            try:
                copy_file_atomic(self.app_pack_path, self.candidate_stage / self.app_pack_path.name, self.app_info["sha256"])
                self.app_pack_file_staged = True
            except (OSError, PipelineError) as error:
                self.app_blocker = f"Verified App Pack could not be staged: {self.sanitized(str(error))}"
                self.errors.append(self.app_blocker)

        app_pack_available = bool(self.app_info and self.app_pack_path and self.app_pack_file_staged)
        provenance: dict[str, Any] = {
            "schemaVersion": 1,
            "status": "candidate",
            "signingState": "candidate-unsigned",
            "signed": False,
            "production": False,
            "note_ref": self.note_ref,
            "core_ref": self.core_ref,
            "flutter_ref": self.flutter_ref,
            "flutter_version": self.flutter_version,
            "engine_revision": self.engine_revision,
            "architecture": self.architecture,
            "hapPath": relative(self.root, self.hap_path),
            "hapSha256": self.hap_info["sha256"],
        }
        if app_pack_available:
            provenance["appPackAvailable"] = True
            provenance["appPackPath"] = relative(self.root, self.app_pack_path)
            provenance["appPackSha256"] = self.app_info["sha256"]
        else:
            provenance["appPackAvailable"] = False
            if self.app_blocker:
                provenance["appPackBlocker"] = self.app_blocker
            elif self.errors:
                provenance["appPackBlocker"] = self.errors[-1]
            elif finalized:
                provenance["appPackBlocker"] = "Hvigor did not emit a verified App Pack"
            else:
                provenance["appPackStatus"] = "pending"

        candidate_provenance = self.candidate_stage / self.provenance_path.name
        write_json_atomic(self.provenance_path, provenance)
        write_json_atomic(candidate_provenance, provenance)
        self.hap_candidate_staged = True
        self.app_pack_staged = app_pack_available
        self.outputs = {
            "artifact_name": f"qflistudio-note-ohos-candidate-{self.architecture}",
            "artifact_path": relative(self.root, self.hap_path),
            "provenance_path": relative(self.root, self.provenance_path),
            "app_pack_path": relative(self.root, self.app_pack_path) if app_pack_available else "",
            "app_pack_available": "true" if app_pack_available else "false",
            "signing_state": "candidate-unsigned",
            "runner_disk_before_bytes": str(self.disk_before),
            "runner_disk_after_bytes": str(self.disk_after_cleanup),
            "blocker": "; ".join(self.errors),
            "hap_verified": "true",
        }
        self.write_outputs()

    def build_app_pack(self) -> None:
        self.phase = "Hvigor App Pack build"
        env = self.make_build_environment()
        # The direct HAP has already been copied to dist/ohos and is preserved.
        app_root = self.root / "ohos" / "build"
        if app_root.exists():
            for old in app_root.glob("**/*.app"):
                if old.is_file():
                    old.unlink()
        code, tail = self.run("app-pack-build.log", [
            "flutter", "build", "app", "--release", "--no-codesign",
            "--target-platform", self.architecture,
        ], env=env, timeout=5400)
        candidates = sorted(path for path in app_root.glob("**/outputs/**/*.app") if path.is_file()) if app_root.exists() else []
        if code != 0:
            capacity = self.is_capacity_failure(tail)
            self.app_blocker = self.failure_text("genuine Hvigor App Pack build", code, tail, capacity)
            return
        self.check_core_integration("verify", "app")
        if len(candidates) != 1:
            self.app_blocker = f"Hvigor assembleApp returned success but emitted {len(candidates)} App Pack files; expected exactly one genuine .app"
            return
        try:
            info = verify_app_pack(candidates[0], self.abi)
        except (PipelineError, OSError, zipfile.BadZipFile, ValueError) as error:
            self.app_blocker = f"Hvigor emitted a .app that failed package-structure verification: {self.sanitized(str(error))}"
            return
        self.dist.mkdir(parents=True, exist_ok=True)
        target = self.dist / candidates[0].name
        if target == self.hap_path or target == self.provenance_path:
            self.app_blocker = "Hvigor App Pack filename conflicts with the HAP/provenance output"
            return
        shutil.copy2(candidates[0], target)
        info["path"] = relative(self.root, target)
        info["sourceOutput"] = relative(self.root, candidates[0])
        info["sha256"] = sha256(target)
        self.app_pack_path = target
        self.app_info = info

    def finalize(self) -> None:
        self.phase = "evidence finalization"
        self.disk_after_build = disk_usage()["free_bytes"]
        if self.hap_info:
            intermediates = self.diagnostics / "intermediates"
            intermediates.mkdir(parents=True, exist_ok=True)
            native_input = self.root / "ohos" / "entry" / "libs" / self.abi / "libapp.so"
            dart_build = self.root / ".dart_tool" / "flutter_build"
            copied: list[dict[str, Any]] = []
            omitted: list[dict[str, Any]] = []
            copied_bytes = 0
            file_limit = 2000
            per_file_limit = 128 * 1024 * 1024
            total_limit = 128 * 1024 * 1024
            for source, name in ((native_input, f"libapp-{self.abi}.so"),):
                if not source.is_file():
                    continue
                size = source.stat().st_size
                digest = sha256(source)
                if size > per_file_limit or copied_bytes + size > total_limit:
                    omitted.append({"source": relative(self.root, source), "sha256": digest, "bytes": size, "reason": "intermediate retention size limit"})
                    continue
                target = intermediates / name
                shutil.copy2(source, target)
                copied.append({"path": relative(self.root, target), "source": relative(self.root, source), "sha256": digest, "bytes": size})
                copied_bytes += size
            if dart_build.is_dir():
                for source in sorted(path for path in dart_build.rglob("*") if path.is_file()):
                    if len(copied) >= file_limit or copied_bytes >= total_limit:
                        break
                    size = source.stat().st_size
                    if size > 8 * 1024 * 1024 or copied_bytes + size > total_limit:
                        continue
                    relative_source = source.relative_to(dart_build)
                    target = intermediates / "flutter_build" / relative_source
                    target.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(source, target)
                    digest = sha256(target)
                    copied.append({"path": relative(self.root, target), "source": relative(self.root, source), "sha256": digest, "bytes": size})
                    copied_bytes += size
            write_json(self.diagnostics / "intermediate-checksums.json", {
                "schemaVersion": 1,
                "files": copied,
                "omitted": omitted,
                "fileLimit": file_limit,
                "perFileLimitBytes": per_file_limit,
                "flutterBuildPerFileLimitBytes": 8 * 1024 * 1024,
                "totalLimitBytes": total_limit,
            })
        write_json(self.diagnostics / "runner-disk-telemetry.json", {
            "before_cleanup": disk_usage_record(self.disk_before),
            "after_cleanup": disk_usage_record(self.disk_after_cleanup),
            "after_build": disk_usage_record(self.disk_after_build),
            "cleanup_errors": self.cleanup_errors,
            "cleanup_scope": "known unused tools on this disposable GitHub-hosted runner only",
            "harmonyOsRecommendedDiskBytes": 100 * 1024**3,
            "claimsRecommendedCapacity": False,
        })
        if self.app_info is None and self.app_blocker and self.app_blocker not in self.errors:
            self.errors.append(self.app_blocker)
        blocker = "; ".join(self.errors)
        if self.native_verification is None:
            self.native_verification = {
                "schemaVersion": 1,
                "status": "blocked",
                "verifier": "tool/verify_native_document_bridges.cjs",
                "reason": self.errors[0] if self.errors else "SDK-backed verifier was not reached",
            }
        write_json(self.diagnostics / "native-document-bridge-verification.json", self.native_verification)
        build_record = {
            "schemaVersion": 1,
            "status": "passed" if self.hap_info and self.app_info and not blocker else "blocked",
            "signingState": "candidate-unsigned",
            "noteRef": self.note_ref,
            "coreRef": self.core_ref,
            "flutterRef": self.flutter_ref,
            "flutterVersion": self.flutter_version,
            "engineRevision": self.engine_revision,
            "architecture": self.architecture,
            "hap": self.hap_info or {"status": "not-verified"},
            "appPack": self.app_info or {"status": "unavailable", "blocker": self.app_blocker or "not attempted because the HAP or toolchain failed"},
            "blocker": blocker,
            "runnerDiskBeforeBytes": self.disk_before,
            "runnerDiskAfterBytes": self.disk_after_cleanup,
            "runnerDiskAfterBuildBytes": self.disk_after_build,
        }
        write_json(self.diagnostics / "build.json", build_record)
        inspection = {
            "schemaVersion": 1,
            "hap": self.hap_info or {"verified": False},
            "appPack": self.app_info or {"verified": False, "blocker": self.app_blocker},
            "candidateArtifactContents": sorted(path.name for path in self.candidate_stage.iterdir()) if self.candidate_stage.exists() else [],
            "blocker": blocker,
        }
        write_json(self.diagnostics / "inspection.json", inspection)
        artifact_name = f"qflistudio-note-ohos-candidate-{self.architecture}" if self.hap_candidate_staged else ""
        candidate_provenance = self.candidate_stage / self.provenance_path.name
        self.outputs = {
            "artifact_name": artifact_name,
            "artifact_path": relative(self.root, self.hap_path) if self.hap_candidate_staged else "",
            "provenance_path": relative(self.root, candidate_provenance) if self.hap_candidate_staged else "",
            "app_pack_path": relative(self.root, self.app_pack_path) if self.app_pack_staged and self.app_pack_path else "",
            "app_pack_available": "true" if self.app_pack_staged else "false",
            "signing_state": "candidate-unsigned",
            "runner_disk_before_bytes": str(self.disk_before),
            "runner_disk_after_bytes": str(self.disk_after_cleanup),
            "blocker": blocker,
            "hap_verified": "true" if self.hap_candidate_staged else "false",
        }
        self.write_outputs()
        self.print_safe_evidence(build_record, inspection)

    def print_safe_evidence(self, build_record: dict[str, Any], inspection: dict[str, Any]) -> None:
        hap = self.hap_info or {}
        app = self.app_info or {}
        print("OHOS candidate signing state: candidate-unsigned (not production)", flush=True)
        print(f"OHOS inputs: note_ref={self.note_ref} core_ref={self.core_ref} flutter_ref={self.flutter_ref} flutter_version={self.flutter_version} engine_revision={self.engine_revision} architecture={self.architecture}", flush=True)
        manifest_path = self.diagnostics / "audit-input-manifest.json"
        if manifest_path.is_file():
            source_hashes = json.loads(manifest_path.read_text(encoding="utf-8")).get("sourceSha256", {})
            for path, digest in sorted(source_hashes.items()):
                print(f"OHOS input: {path} sha256={digest}", flush=True)
        if self.native_verification:
            print(f"OHOS SDK-backed native document bridge verification: {self.native_verification.get('status')}", flush=True)
        else:
            print("OHOS SDK-backed native document bridge verification: blocked before invocation", flush=True)
        if hap:
            print(f"OHOS HAP: {relative(self.root, self.hap_path)} sha256={sha256(self.hap_path)} bytes={self.hap_path.stat().st_size}", flush=True)
        if app and self.app_pack_path:
            print(f"OHOS App Pack: {relative(self.root, self.app_pack_path)} sha256={sha256(self.app_pack_path)} bytes={self.app_pack_path.stat().st_size}", flush=True)
        else:
            print(f"OHOS App Pack unavailable: {self.app_blocker or 'not produced'}", flush=True)
        print(f"OHOS intermediate manifest: {relative(self.root, self.diagnostics / 'intermediate-checksums.json')}", flush=True)
        checksum_manifest = self.diagnostics / "intermediate-checksums.json"
        if checksum_manifest.is_file():
            manifest = json.loads(checksum_manifest.read_text(encoding="utf-8"))
            for item in manifest.get("files", []):
                print(f"OHOS intermediate: {item['path']} sha256={item['sha256']} bytes={item['bytes']}", flush=True)
        telemetry_path = self.diagnostics / "runner-disk-telemetry.json"
        if telemetry_path.is_file():
            telemetry = json.loads(telemetry_path.read_text(encoding="utf-8"))
            before = telemetry["before_cleanup"]
            after = telemetry["after_cleanup"]
            print(f"OHOS runner disk: free_bytes_before_cleanup={before['free_bytes']} total_bytes={before['total_bytes']} free_bytes_after_cleanup={after['free_bytes']}", flush=True)
        summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
        if summary_path:
            lines = [
                "## OHOS candidate evidence",
                "",
                "Signing: `candidate-unsigned` (not production)",
                f"Inputs: note `{self.note_ref}`, core `{self.core_ref}`, Flutter `{self.flutter_ref}`, version `{self.flutter_version}`, engine `{self.engine_revision}`, architecture `{self.architecture}`",
                "",
            ]
            if manifest_path.is_file():
                lines.append("Input SHA-256:")
                lines.extend(f"- `{path}` `{digest}`" for path, digest in sorted(source_hashes.items()))
            if hap:
                lines.append(f"HAP: `{relative(self.root, self.hap_path)}` SHA-256 `{sha256(self.hap_path)}` ({self.hap_path.stat().st_size} bytes)")
            else:
                lines.append("HAP: not verified")
            if app and self.app_pack_path:
                lines.append(f"App Pack: `{relative(self.root, self.app_pack_path)}` SHA-256 `{sha256(self.app_pack_path)}` ({self.app_pack_path.stat().st_size} bytes)")
            else:
                lines.append(f"App Pack unavailable: {self.app_blocker or 'not produced'}")
            lines.extend([
                f"Disk free bytes before cleanup: `{self.disk_before}`",
                f"Disk free bytes after cleanup: `{self.disk_after_cleanup}`",
                f"Disk free bytes after build: `{self.disk_after_build}`",
                f"Blocker: {build_record.get('blocker') or 'none'}",
                f"Native bridge verifier: `{self.native_verification.get('status') if self.native_verification else 'blocked before invocation'}`; see `{relative(self.root, self.diagnostics / 'native-document-bridge-verification.json')}`",
                f"Intermediate checksum manifest: `{relative(self.root, self.diagnostics / 'intermediate-checksums.json')}`",
            ])
            with open(summary_path, "a", encoding="utf-8") as summary:
                summary.write("\n".join(lines) + "\n")

    def write_outputs(self) -> None:
        output_path = os.environ.get("GITHUB_OUTPUT")
        if not output_path:
            return
        with open(output_path, "a", encoding="utf-8") as output:
            for key, value in self.outputs.items():
                escaped = value.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
                output.write(f"{key}={escaped}\n")

    def execute(self) -> int:
        try:
            self.validate_runner()
        except PipelineError as error:
            print(f"::error::{error}", flush=True)
            return 1
        self.diagnostics.mkdir(parents=True, exist_ok=True)
        self.candidate_stage.parent.mkdir(parents=True, exist_ok=True)
        shutil.rmtree(self.candidate_stage, ignore_errors=True)
        try:
            self.validate_inputs()
            self.verify_checkouts()
            self.capture_source_manifest()
            self.cleanup_runner_tools()
            self.write_environment("build-environment-before.json")
            base_env = os.environ.copy()
            sdk_info = self.download_sdk(base_env)
            self.install_flutter(base_env)
            self.prepare_and_build_hap(sdk_info)
            self.build_app_pack()
        except PipelineError as error:
            message = str(error)
            self.errors.append(message)
            if error.capacity and not message.startswith("OHOS hosted-runner capacity blocker"):
                self.errors[-1] = f"OHOS hosted-runner capacity blocker: {message}"
        except Exception as error:  # Preserve diagnostics and the already-verified HAP.
            message = self.sanitized(f"{type(error).__name__}: {error}")
            self.errors.append(f"OHOS candidate workflow failed during {self.phase}: {message}")
        finally:
            try:
                native_result = self.native_verification or {
                    "schemaVersion": 1,
                    "status": "blocked",
                    "verifier": "tool/verify_native_document_bridges.cjs",
                    "reason": self.errors[0] if self.errors else "SDK-backed verifier was not reached",
                }
                if self.hap_info:
                    self.stage_verified_hap(finalized=True)
                write_json(self.diagnostics / "native-document-bridge-verification.json", native_result)
                self.finalize()
            except Exception as error:
                message = self.sanitized(f"{type(error).__name__}: {error}")
                print(f"::error::Could not finalize OHOS diagnostics: {message}", flush=True)
                self.errors.append(f"diagnostic finalization failed: {message}")
                self.outputs = {
                    "artifact_name": f"qflistudio-note-ohos-candidate-{self.architecture}" if self.hap_candidate_staged else "",
                    "artifact_path": relative(self.root, self.hap_path) if self.hap_candidate_staged else "",
                    "provenance_path": relative(self.root, self.provenance_path) if self.hap_candidate_staged else "",
                    "app_pack_path": relative(self.root, self.app_pack_path) if self.app_pack_staged and self.app_pack_path else "",
                    "app_pack_available": "true" if self.app_pack_staged else "false",
                    "signing_state": "candidate-unsigned",
                    "runner_disk_before_bytes": str(self.disk_before),
                    "runner_disk_after_bytes": str(self.disk_after_cleanup),
                    "blocker": self.errors[-1],
                    "hap_verified": "true" if self.hap_candidate_staged else "false",
                }
                self.write_outputs()
        if self.errors or self.app_blocker or not self.hap_info or not self.app_info:
            blocker = self.outputs.get("blocker", "OHOS candidate packaging incomplete")
            print(f"::error title=OHOS candidate packaging incomplete::{blocker}", flush=True)
            return 1
        return 0


def disk_usage_record(free_bytes: int) -> dict[str, int]:
    total = shutil.disk_usage("/").total
    return {"free_bytes": free_bytes, "total_bytes": total}


def command_version(args: list[str]) -> str:
    try:
        result = subprocess.run(args, capture_output=True, text=True, timeout=30, check=False)
        value = (result.stdout + " " + result.stderr).strip().splitlines()
        return " ".join(value[:2])[:160]
    except (OSError, subprocess.SubprocessError):
        return "unavailable"


def relative(root: Path, path: Path) -> str:
    return path.resolve().relative_to(root.resolve()).as_posix()


def zip_names(archive: zipfile.ZipFile) -> list[str]:
    return [name.replace("\\", "/") for name in archive.namelist() if not name.endswith("/")]


def module_manifest(archive: zipfile.ZipFile, names: list[str]) -> dict[str, Any]:
    candidates = [name for name in names if Path(name).name.lower() == "module.json"]
    if len(candidates) != 1:
        raise PipelineError(f"package must contain one module.json manifest; found {len(candidates)}")
    try:
        data = json.loads(archive.read(candidates[0]).decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        raise PipelineError(f"module.json is not valid package JSON: {error}") from error
    module = data.get("module")
    if not isinstance(module, dict) or module.get("name") != "entry" or module.get("type") != "entry":
        raise PipelineError("package module.json does not describe the expected entry module")
    if not module.get("abilities") or not module.get("deviceTypes"):
        raise PipelineError("entry module manifest lacks abilities or deviceTypes")
    return {"manifestPath": candidates[0], "moduleName": module["name"], "moduleType": module["type"], "abilityCount": len(module["abilities"]), "deviceTypes": module["deviceTypes"]}


def diagnostic_file(root: Path, path: Path, byte_limit: int) -> dict[str, Any]:
    result: dict[str, Any] = {"relativePath": path.relative_to(root).as_posix()}
    try:
        if any(part.is_symlink() for part in (path, *path.parents) if part.is_relative_to(root)):
            return {**result, "status": "symlink-not-read"}
        if not path.is_file():
            return {**result, "status": "missing-or-not-file"}
        info = path.stat()
        result.update({"sizeBytes": info.st_size, "modifiedUnixNs": info.st_mtime_ns})
        if info.st_size > byte_limit:
            return {**result, "status": "byte-limit-not-read"}
        result.update({"status": "observed", "sha256": sha256(path)})
        if path.suffix == ".so":
            with path.open("rb") as source:
                result["headerHex"] = source.read(64).hex()
    except (OSError, ValueError, OverflowError) as error:
        result["status"] = "diagnostic-error"
        result["errorType"] = type(error).__name__
    return result


def hap_libapp_members(archive: zipfile.ZipFile, architecture_abi: str) -> list[zipfile.ZipInfo]:
    # Keep duplicate ZIP entries distinct and reject aliases to the canonical path.
    return [member for member in archive.infolist()
            if not member.is_dir()
            and Path(member.filename.replace("\\", "/")).name == "libapp.so"
            and architecture_abi in member.filename.replace("\\", "/")]


def select_hap_libapp(archive: zipfile.ZipFile, architecture_abi: str) -> zipfile.ZipInfo:
    members = hap_libapp_members(archive, architecture_abi)
    expected_name = f"libs/{architecture_abi}/libapp.so"
    if len(members) != 1 or members[0].filename != expected_name or members[0].file_size == 0:
        raise PipelineError(f"HAP must contain exactly one non-empty canonical {expected_name}; duplicates and alternate paths are rejected")
    return members[0]


def libapp_binary_difference(expected_native: Path, archive: zipfile.ZipFile, member: zipfile.ZipInfo) -> dict[str, Any]:
    limit = 128 * 1024 * 1024
    native_size = expected_native.stat().st_size
    member_size = member.file_size
    result: dict[str, Any] = {"byteLimit": limit, "nativeSizeBytes": native_size, "memberSizeBytes": member_size}
    if max(native_size, member_size) > limit:
        return {**result, "status": "byte-limit-not-compared"}
    differing = 0
    first = last = None
    offset = 0
    with expected_native.open("rb") as native, archive.open(member) as packaged:
        result["nativeHeaderHex"] = native.read(64).hex()
        result["packagedHeaderHex"] = packaged.read(64).hex()
        result["headerLimitBytes"] = 64
        native.seek(0)
        packaged.seek(0)
        while True:
            left, right = native.read(1024 * 1024), packaged.read(1024 * 1024)
            if not left and not right:
                break
            if left != right:
                common = min(len(left), len(right))
                count = sum(left[index] != right[index] for index in range(common))
                differing += count + abs(len(left) - len(right))
                begin = next((index for index in range(common) if left[index] != right[index]), common)
                finish = (max(len(left), len(right)) - 1 if len(left) != len(right)
                          else next(index for index in range(common - 1, -1, -1) if left[index] != right[index]))
                if first is None:
                    first = offset + begin
                last = offset + finish
            offset += max(len(left), len(right))
        windows = []
        for point in sorted({value for value in (first, last) if value is not None}):
            start = max(0, point - 8)
            native.seek(min(start, native_size))
            packaged.seek(min(start, member_size))
            windows.append({"offset": start, "nativeHex": native.read(32).hex(), "packagedHex": packaged.read(32).hex()})
    result.update({"status": "compared", "differingByteCount": differing, "firstDifferingOffset": first,
                   "lastDifferingOffset": last, "hexWindowLimitBytes": 32, "windows": windows,
                   "meaning": "diagnostic only; no transform or checksum acceptance is inferred"})
    return result


def write_hap_libapp_diagnostics(
    destination: Path,
    root: Path,
    hap_path: Path,
    architecture_abi: str,
    expected_native: Path,
    packaged_native_evidence: dict[str, Any],
) -> dict[str, Any]:
    native = {
        "relativePath": relative(root, expected_native),
        "sizeBytes": expected_native.stat().st_size,
        "sha256": sha256(expected_native),
    }
    with zipfile.ZipFile(hap_path) as archive:
        members = hap_libapp_members(archive, architecture_abi)
        member_records = [
            {
                "name": member.filename,
                "sizeBytes": len(data := archive.read(member)),
                "sha256": hashlib.sha256(data).hexdigest(),
            }
            for member in members
        ]
        selected = None
        selection_error = None
        try:
            selected = select_hap_libapp(archive, architecture_abi)
        except PipelineError as error:
            selection_error = str(error)
        difference = {"status": "not-compared", "reason": "requires one exact requested-ABI member"}
        if selected is not None:
            try:
                difference = libapp_binary_difference(expected_native, archive, selected)
            except (OSError, ValueError, OverflowError) as error:
                difference = {"status": "diagnostic-error", "errorType": type(error).__name__}
    evidence = {
        "schemaVersion": 3,
        "binaryDifference": difference,
        "binaryDifferenceInputs": "pre-packaging module versus canonical HAP member; diagnostic only",
        "requestedABI": architecture_abi,
        "hap": {
            "relativePath": relative(root, hap_path),
            "sizeBytes": hap_path.stat().st_size,
            "sha256": sha256(hap_path),
        },
        "regeneratedInput": native,
        "regeneratedInputRole": "pre-packaging module; retained independently of strict expected input",
        "packagingInput": packaged_native_evidence,
        "requestedAbiLibappMembers": member_records,
        "selectedMember": selected.filename if selected is not None else None,
        "selection": "one non-empty canonical requested-ABI member; duplicate and alternate paths rejected",
        "selectionError": selection_error,
        "comparison": "strict independent packaging-input SHA-256 equals canonical HAP member SHA-256",
    }
    write_json(destination, evidence)
    print(
        "OHOS HAP libapp checksum evidence: "
        + json.dumps(evidence, sort_keys=True, separators=(",", ":")),
        flush=True,
    )
    return evidence


def verify_hap_archive(archive: zipfile.ZipFile, architecture_abi: str,
                       expected_native: Path | None = None) -> dict[str, Any]:
    names = zip_names(archive)
    module = module_manifest(archive, names)
    app_library = select_hap_libapp(archive, architecture_abi)
    runtime_libraries = [name for name in names if Path(name).name == "libflutter.so" and architecture_abi in Path(name).parts]
    if len(runtime_libraries) != 1 or archive.getinfo(runtime_libraries[0]).file_size == 0:
        raise PipelineError(f"HAP must contain one non-empty {architecture_abi} Flutter runtime library")
    asset_manifests = [name for name in names if name.endswith("flutter_assets/AssetManifest.bin")]
    if not asset_manifests:
        raise PipelineError("HAP lacks Flutter AssetManifest.bin content")
    native_digest = None
    if expected_native:
        native_digest = sha256(expected_native)
        packaged_digest = hashlib.sha256(archive.read(app_library)).hexdigest()
        if native_digest != packaged_digest:
            raise PipelineError(
                "HAP native libapp.so checksum differs from the independent packaging-stage input; "
                f"requested ABI={architecture_abi}; regenerated sha256={native_digest}; "
                f"selected member={app_library.filename} sha256={packaged_digest}"
            )
    return {
        "verified": True,
        "format": "HAP",
        "module": module,
        "architectureAbi": architecture_abi,
        "applicationLibrary": app_library.filename,
        "applicationLibrarySha256": hashlib.sha256(archive.read(app_library)).hexdigest(),
        "runtimeLibrary": runtime_libraries[0],
        "runtimeLibrarySha256": hashlib.sha256(archive.read(runtime_libraries[0])).hexdigest(),
        "runtimeLibraryBytes": archive.getinfo(runtime_libraries[0]).file_size,
        "assetManifest": asset_manifests[0],
        "nativeInputMatchesPackage": expected_native is None or native_digest is not None,
        "memberCount": len(names),
    }


def verify_hap(path: Path, architecture_abi: str, expected_native: Path) -> dict[str, Any]:
    if not path.is_file() or path.stat().st_size == 0 or not zipfile.is_zipfile(path):
        raise PipelineError("Hvigor did not emit a non-empty ZIP-based HAP package")
    try:
        with zipfile.ZipFile(path) as archive:
            result = verify_hap_archive(archive, architecture_abi, expected_native)
    except zipfile.BadZipFile as error:
        raise PipelineError(f"HAP package is structurally invalid: {error}") from error
    result["sizeBytes"] = path.stat().st_size
    result["sha256"] = sha256(path)
    return result


def verify_app_pack(path: Path, architecture_abi: str) -> dict[str, Any]:
    if not path.is_file() or path.stat().st_size == 0 or not zipfile.is_zipfile(path):
        raise PipelineError("Hvigor .app output is not a non-empty archive package")
    with zipfile.ZipFile(path) as app_pack:
        names = zip_names(app_pack)
        if not any(Path(name).name.lower() == "pack.info" for name in names):
            raise PipelineError(".app archive lacks the App Pack pack.info manifest")
        hap_members = [name for name in names if name.lower().endswith(".hap")]
        if not hap_members:
            raise PipelineError(".app archive contains no real HAP module")
        valid_haps: list[dict[str, Any]] = []
        for member in hap_members:
            try:
                with zipfile.ZipFile(io.BytesIO(app_pack.read(member))) as hap:
                    details = verify_hap_archive(hap, architecture_abi)
                    details["memberPath"] = member
                    valid_haps.append(details)
            except (zipfile.BadZipFile, PipelineError):
                continue
        if not valid_haps:
            raise PipelineError(".app archive has no structurally valid entry HAP with the requested architecture")
        selected = next((item for item in valid_haps if item["module"]["moduleName"] == "entry"), None)
        if selected is None:
            raise PipelineError(".app archive does not contain a verified entry module")
        return {
            "verified": True,
            "format": "HarmonyOS App Pack",
            "packManifest": next(name for name in names if Path(name).name.lower() == "pack.info"),
            "embeddedHapCount": len(hap_members),
            "verifiedEntryModule": selected,
            "memberCount": len(names),
            "sizeBytes": path.stat().st_size,
            "sha256": sha256(path),
        }


def main() -> int:
    return OhosPipeline().execute()


if __name__ == "__main__":
    raise SystemExit(main())
