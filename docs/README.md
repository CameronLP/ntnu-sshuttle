# Documentation

| Document | What it covers |
| --- | --- |
| [README](../README.md) | Install, usage, options, troubleshooting |
| [ARCHITECTURE](ARCHITECTURE.md) | How the wrapper works, design decisions, security model |
| [DEVELOPMENT](DEVELOPMENT.md) | Local setup, manual test matrix, style, release process |
| [ROADMAP](ROADMAP.md) | Development plan: known problems, releases, risks |
| [CHANGELOG](../CHANGELOG.md) | What changed, release by release |
| [CONTRIBUTING](../CONTRIBUTING.md) | How to contribute |

This project is a thin, auditable wrapper: `tbane` builds a small root
launcher and hands the actual work to [sshuttle](https://sshuttle.readthedocs.io/).
Nothing here reimplements a VPN — see [ARCHITECTURE](ARCHITECTURE.md) for the
why.
