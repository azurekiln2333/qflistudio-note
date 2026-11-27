# Shared WSL workspace audit reports

Date received: 2026-11-26

This record captures owner-provided audits received through Herdr. The QFLINote workspace did not inspect the guest filesystems, start or mount the distributions, or alter their VHDs.

## qflistudio

The owner reports GitHub parity is incomplete, the old workspace's `main` is being merged and has conflicts, and the target checkout remains at `7104c64`. The three distributions are stopped and registered. The owner cannot confirm they are disposable because guest contents were not inspected. Evidence is limited to registration metadata and VHD paths and lengths.

| Distribution | VHD path | Host file length in bytes |
| --- | --- | ---: |
| `ubuntu` | `D:/MyNewProjects/qflistudio/.artifacts/terminal-runtime-test/ubuntu/ext4.vhdx` | 19,723,714,560 |
| `al3-clean` | `D:/MyNewProjects/qflistudio/.artifacts/terminal-runtime-test/al3-clean/ext4.vhdx` | 13,742,637,056 |
| `al3` | `D:/MyNewProjects/qflistudio/.artifacts/terminal-runtime-test/al3/ext4.vhdx` | 7,114,588,160 |

The owner identified only these three distributions and their corresponding VHDs as possible cleanup candidates after review. This report does not authorize cleanup. Do not start, unregister, delete, or clean these distributions or the wider `.artifacts` directory. First complete GitHub and target parity, inspect guest-only data, preserve required data, and obtain separate cleanup approval.

## qfli-java

The owner reports `qfli-java-build` is stopped. Its `BasePath` is `D:/MyNewProjects/qfli_java/build/wsl/qfli-java-build` and contains only `ext4.vhdx`. Host file length and qemu-img actual size are 84,817,215,488 bytes; virtual size is 1 TiB; the dirty flag is clear; and qemu-img check reports zero container errors. The audit did not start or mount WSL, unregister the distribution, or alter/delete the VHDX.

Repository documentation says generated OpenJDK make images, output, modules, launchers, licenses, and a source archive exist in the guest. Current ext4 contents and guest-only user source/configuration remain unverified because no offline ext4 reader is installed. After parity, obtain a guest file inventory and migrate or back up unique source/configuration before cleanup. The only post-parity candidate identified is the registered `qfli-java-build` distribution. Do not target the whole `build` directory or sibling distributions. Separate cleanup approval is still required.

## Shared cleanup gate

Do not start, mount, unregister, delete, or clean any listed guest or VHD during the QFLINote migration. Do not clean the wider `.artifacts` or Java `build` directories. Complete GitHub and target parity first, inventory guest-only files, back up required data, then obtain separate approval. Any later cleanup must target only the named registered distribution(s) and corresponding VHD(s).
