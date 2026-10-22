# Official editor reference, checked 2026-10-22

- VS Code Markdown documentation: `https://code.visualstudio.com/docs/languages/markdown`. Documents heading outline/navigation, source/preview workflows and Markdown assistance. Note implements direct outline/TOC, source editing and preview using its offline renderer.
- IntelliJ IDEA Markdown documentation: `https://www.jetbrains.com/help/idea/markdown.html`. Documents dedicated highlighting/formatting, adjacent live preview and fenced language support. Note reuses the actual renderer/highlighter, with narrow-screen mode changes and source-fidelity regressions.

Product choices: direct Tools controls, local file links/images, statistics/table formatting, standalone HTML, source diagnostics and navigable Problems. Diagram/math features that need an unbundled remote renderer retain readable source. No downloadable plugin, CDN, remote image or external link workflow was added.

This is a comparison of useful workflows, not a feature-parity or external-IDE test claim. The task's actual behavior is established by Note tests and package evidence.
