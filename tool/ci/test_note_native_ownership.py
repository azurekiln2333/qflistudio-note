"""Hosted regressions for rejecting incomplete installed-UID ownership proof."""
from __future__ import annotations

import unittest

import check_note_native_ownership as gate


UID = 10123
INSTALLED = "/data/app/com.azurekiln.qfli.note-test/lib/x86_64/" + gate.PROBE_NAME
DIGEST = "ab" * 32


def complete_proof() -> dict:
    """Authored proof fixture; this is not device or process execution evidence."""
    leader, grouped, escaped = 102, 103, 104

    def stage(pids: list[int]) -> dict:
        return {"matchedPids": pids, "directoryReadComplete": True, "selfObserved": True,
                "numericEntries": 9, "parsedStats": 5,
                "skippedStats": {"enoent": 1, "esrch": 1, "eacces": 1, "eperm": 1}}

    def child(pid: int, group: int) -> dict:
        return {"pid": pid, "startTicks": "1002", "pgid": group, "sid": group,
                "adoptedBy": 101, "termAcknowledged": True, "termSignal": 15,
                "killSignal": 9, "waitidCode": 2, "waitidStatus": 9, "waitStatus": 9}

    census = {
        "method": "proc-numeric-pid-ppid", "claim": "fixed-three-fixtures",
        "universalCompleteness": False,
        "preflight": stage([]), "beforeRootExit": stage([leader]),
        "afterRootExit": stage([leader, grouped, escaped]),
        "beforeTerm": stage([escaped, grouped, leader]),
        "beforeKill": stage([grouped, leader, escaped]), "afterCleanup": stage([]),
        "preflightWait": {"return": -1, "errno": 10},
        "beforeAdoptionWaits": [{"pid": grouped, "return": -1, "errno": 10},
                                {"pid": escaped, "return": -1, "errno": 10}],
    }
    observations = {
        "probeStartTicks": "1000", "elapsedMs": 25,
        "leader": {"pid": leader, "startTicks": "1001", "pgid": leader, "sid": leader,
                   "waitidCode": 1, "waitidStatus": 23, "waitStatus": 5888,
                   "pinnedAtGroupKill": True},
        "groupChild": child(grouped, leader), "escapedChild": child(escaped, escaped),
        "childCensus": census,
        "heldPipes": {"stdoutRead": -1, "stdoutErrno": 11, "stderrRead": -1,
                      "stderrErrno": 11, "stdoutBytes": 4, "stderrBytes": 4},
        "finalPipes": {"stdoutRead": 0, "stderrRead": 0},
        "finalWait": {"return": -1, "errno": 10},
    }
    native = {"schema": 1, "scope": gate.SCOPE, "uid": UID, "pid": 101,
              "pageSize": 4096, "observations": observations,
              **{name: True for name in gate.BOOLEAN_FIELDS}}
    return {"schema": 1, "scope": gate.SCOPE, "native": native,
            "targetPackage": gate.TARGET, "targetUid": UID, "installedPath": INSTALLED,
            "installedSha256": DIGEST, "api": 29, "abi": "x86_64"}


class OwnershipProofTest(unittest.TestCase):
    def verify(self, proof: dict) -> None:
        gate.verify_proof(proof, UID, INSTALLED, DIGEST, 29, 4096)

    def reject_change(self, path: tuple[str | int, ...], replacement: object) -> None:
        proof = complete_proof()
        node = proof
        for key in path[:-1]:
            node = node[key]
        node[path[-1]] = replacement
        with self.assertRaises(gate.Failure):
            self.verify(proof)

    def test_complete_bounded_observations(self) -> None:
        self.verify(complete_proof())

    def test_exact_independent_fixture_sets_at_every_stage(self) -> None:
        for stage in ("afterRootExit", "beforeTerm", "beforeKill"):
            for ids in ([102, 103], [102, 103, 103], [102, 103, 105], [102, 103, True]):
                with self.subTest(stage=stage, ids=ids):
                    self.reject_change(("native", "observations", "childCensus", stage, "matchedPids"), ids)
        for stage, ids in (("preflight", [102]), ("beforeRootExit", [103]),
                           ("beforeRootExit", [102, 103]), ("afterCleanup", [104])):
            with self.subTest(stage=stage, ids=ids):
                self.reject_change(("native", "observations", "childCensus", stage, "matchedPids"), ids)

    def test_incomplete_or_unaccounted_scan_fails(self) -> None:
        for stage in ("preflight", "beforeRootExit", "afterRootExit", "beforeTerm", "beforeKill", "afterCleanup"):
            for field, value in (("directoryReadComplete", False), ("selfObserved", False),
                                 ("numericEntries", 10), ("parsedStats", 0), ("numericEntries", 32769)):
                with self.subTest(stage=stage, field=field):
                    self.reject_change(("native", "observations", "childCensus", stage, field), value)

    def test_nonchild_controls_require_echild_and_both_leaf_ids(self) -> None:
        base = ("native", "observations", "childCensus")
        for key, value in (("return", 0), ("errno", 0), ("errno", True)):
            self.reject_change(base + ("preflightWait", key), value)
        for index in (0, 1):
            for key, value in (("return", 0), ("errno", 0), ("pid", 102)):
                with self.subTest(index=index, key=key):
                    self.reject_change(base + ("beforeAdoptionWaits", index, key), value)
        self.reject_change(base + ("beforeAdoptionWaits", 1, "pid"), 103)

    def test_scope_and_closed_evidence_fields(self) -> None:
        base = ("native", "observations", "childCensus")
        for value in (True, 0, None):
            self.reject_change(base + ("universalCompleteness",), value)
        self.reject_change(base + ("method",), "known-pid-query")
        self.reject_change(base + ("claim",), "all-processes")
        proof = complete_proof()
        proof["native"]["observations"]["childCensus"]["afterRootExit"]["invented"] = True
        with self.assertRaises(gate.Failure):
            self.verify(proof)

    def test_native_final_eof_and_echild_remain_mandatory(self) -> None:
        for pipe in ("stdoutRead", "stderrRead"):
            self.reject_change(("native", "observations", "finalPipes", pipe), -1)
            self.reject_change(("native", "observations", "finalPipes", pipe), 1)
        self.reject_change(("native", "observations", "finalWait", "return"), 0)
        self.reject_change(("native", "observations", "finalWait", "errno"), 0)
        for flag in ("nativeStdoutEof", "nativeStderrEof", "noChildren", "childCensusVerified"):
            self.reject_change(("native", flag), False)

    def test_existing_wait_identity_and_package_bindings_remain_mandatory(self) -> None:
        for path, value in (
            (("native", "observations", "leader", "pinnedAtGroupKill"), False),
            (("native", "observations", "groupChild", "adoptedBy"), 999),
            (("native", "observations", "escapedChild", "waitStatus"), 0),
            (("targetUid",), 2000), (("native", "uid"), 2000),
            (("installedSha256",), "cd" * 32), (("targetPackage",), gate.TEST_PACKAGE),
        ):
            with self.subTest(path=path):
                self.reject_change(path, value)


if __name__ == "__main__":
    unittest.main()
