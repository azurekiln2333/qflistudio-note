# Shared-core dependency confirmation

Date received through Herdr: 2026-11-26

- Canonical repository: https://github.com/azurekiln2333/qflistudio-core.git
- Default branch: main
- E-drive sibling directory: E:/MyNewProjects/QFLIProjects/qflistudio-core
- Package/import identifier: qfli_studio_core
- Required target sibling path: ../qflistudio-core
- Approved migration revision: 476a30acee21dc486ee2849dd8064a7be665e4d5
- The core coordinator reports GitHub Actions run 45656065902 succeeded on that revision.
- The user's 2026-11-27 17:00 core-last decision supersedes waiting for a final core migration SHA. Finish this consumer's gate, CI, target parity and handoff on the approved pin. Record the pin in done.json and list "CORE_REF bump after the final core push" in notes as pending follow-up, not a blocker. The later coordinated bump must pass its own gate and CI.
- The core coordinator reports that no QFLINote files were inspected or changed, and no local build/test/install was run.

In a QFLINote workflow, check out both repositories into sibling directories with these names. Change both old relative paths in the QFLINote pubspec as part of migration; keep the existing package name. Confirm that the workflow token can fetch the core repository before relying on it.
