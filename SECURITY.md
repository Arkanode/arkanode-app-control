# Security policy

## Report a vulnerability

Use [GitHub private vulnerability reporting](https://github.com/Arkanode/arkanode-app-control/security/advisories/new) to contact the maintainer. Keep security details out of public issues and pull requests.

Include the affected component, version or commit, platform, expected behavior, observed impact and the smallest reproduction you can provide with fictional data. Remove passwords, tokens, private keys, project identifiers and personal information from logs and screenshots.

Test only on a local instance or a dedicated project you control. A required update or maintenance policy can block every user of a targeted app. Never test a report against a live policy or another team's project.

## Supported versions

Security fixes target the latest stable source on `main` and are merged into `develop`. Use the latest patch of the current stable release. Development snapshots and older tags are available for comparison. See the [1.0.1 security update](docs/release-1.0.1.md) and [1.1.0 candidate notes](docs/release-1.1.0.md). A candidate is still under evaluation.

If a credential may have been exposed, revoke or rotate it at the provider immediately. Review administrator grants and change history. The SDK controls presentation. Protect sensitive operations separately on the server.
