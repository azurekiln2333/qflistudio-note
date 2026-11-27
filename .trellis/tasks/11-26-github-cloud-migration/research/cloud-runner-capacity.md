# Cloud runner and CI research

Date reviewed: 2026-11-26

## Official capacity constraints

- GitHub's hosted-runner resource table lists 14 GB of SSD storage for standard Linux runners. Public/private repositories have different CPU and memory allocations, but neither changes the standard runner's disk capacity.
- The current HarmonyOS command-line CI guide recommends a Linux build environment with at least 16 GB memory and 100 GB disk.
- GitHub's larger hosted runners are offered to GitHub Team and Enterprise Cloud organizations and incur usage charges. The current repository owner is a personal user account, so that runner path is not currently available in this repository's account structure.
- A suitably sized remote self-hosted Actions runner is an alternative. It still requires existing or newly provisioned cloud compute. No compute provider, budget, organization, or runner is configured in this repository.

## QFLINote toolchain evidence

- The source uses a custom Flutter OHOS toolchain installed outside the repository at `<flutter-ohos-sdk>`. The OHOS source records also reference a local DevEco/HarmonyOS SDK.
- The source contains tool/ohos scripts and an ARM64 HAP structural verifier. These files establish some package checks, but do not establish a reproducible hosted runner image or an installer for each platform.
- The project has Android, iOS, Linux, macOS, OHOS, and Windows source trees. No GitHub workflow or alternate CI configuration was found.
- The shared core path currently depends on a sibling checkout. The owner must provide the canonical repository URL and revision before CI can check it out reproducibly.

## Decision after the initial capacity review

Use a standard GitHub-hosted runner for the first OHOS HAP attempt. Measure free space before and after removing only unused preinstalled tools on the ephemeral runner. Try the pinned toolchain and record precise failure evidence if disk space prevents completion. No paid fallback, organization creation, local build or repository transfer is authorized. The core coordinator has supplied the provisional immutable input in core-dependency.md.
