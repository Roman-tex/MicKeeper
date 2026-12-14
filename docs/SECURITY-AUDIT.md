# Security audit

Date: 2026-12-15. Scope: the app at 0.1.0, the build scripts, the GitHub Actions workflows and the full Git history.

## Threat model

MicKeeper runs as the logged-in user, reads audio device metadata, changes the system default input and makes one network request. It holds no credentials and stores only the chosen device's UID and name and a few flags in `UserDefaults`. The assets worth protecting are therefore the user's Mac, reached through the update check or a tampered download, and the integrity of the published disk image, reached through the build pipeline.

## Fixed

| # | Severity | Finding | Fix |
| --- | --- | --- | --- |
| 1 | Medium | The DMG packaging step pinned `dmgbuild` by version only and left its dependencies `ds-store` and `mac-alias` unpinned. A malicious new release of either would be installed and run in the release job, where it could alter the disk image before it is checksummed and attested. | `scripts/dmg/requirements.txt` pins all three packages with SHA-256 hashes; `package-dmg.sh` installs with `--require-hashes`. Dependabot proposes updates as pull requests. |
| 2 | Medium | Workflows referenced actions by mutable major tags (`@v7`). Moving a tag would change the code that runs with `contents: write` and `id-token: write` in the release job. | Every action is pinned to a full commit SHA with the version in a comment; Dependabot updates the SHA. |
| 3 | Low | `actions/checkout` left the job token in `.git/config`, readable by every later step, including third-party code from finding 1. | `persist-credentials: false`. The release step passes the token to `gh` explicitly. |

## Checked, no change needed

- **Update check.** HTTPS only, under App Transport Security defaults, via an ephemeral `URLSession` with request and resource timeouts. The response is decoded into a fixed structure; drafts and prereleases are ignored; the release link is accepted only as `https://github.com/Roman-tex/MicKeeper/releases/tag/<tag>` without credentials, port, query or fragment, and the tag must be a plain version such as `v1.2.3`. Covered by `ReleaseVersionTests`.
- **Opened URLs.** The app opens only that validated link and two constant GitHub addresses.
- **Privileges.** No audio capture, so no microphone permission; no Accessibility, admin rights, helper tools or daemons. Launch at login goes through `SMAppService`, which the user can revoke in System Settings.
- **Code signing.** Hardened runtime is enabled and applied explicitly to the ad-hoc release signature; `build.sh` runs `codesign --verify --deep --strict` and checks both architectures.
- **Download integrity.** Each release carries a SHA-256 checksum and a signed build provenance attestation (`gh attestation verify`).
- **Workflows.** Default token permissions are read-only in CI. Pull requests use `pull_request`, not `pull_request_target`, so forks get no secrets. No untrusted input (branch names, PR titles) is expanded into shell commands; the tag reaches scripts only through `GITHUB_REF_NAME`.
- **Repository and history.** All commits on every branch were searched for keys, tokens, private keys and passwords: none found. Commit authors use GitHub `noreply` addresses. `.gitignore` excludes `.env`, signing certificates, provisioning profiles and keys. No environment variables are needed, so there is no `.env.example`.

## Accepted risks

- **Not notarized.** Notarization needs a paid Apple Developer account. Users must allow the first launch in System Settings; the checksum and attestation are the integrity check until the app is notarized.
- **No App Sandbox.** The app writes the system default input through Core Audio and registers a login item. Whether both keep working inside the sandbox has not been verified on hardware. Adopting the sandbox, with the network client entitlement for the update check, is the next hardening step.

## How to repeat

```sh
git log -p --all | grep -nEi 'api[_-]?key|secret|token|password|BEGIN .*PRIVATE|ghp_|github_pat_|AKIA'
git log --all --format='%ae' | sort -u
codesign -dv --verbose=2 .build/xcode/Build/Products/Release/MicKeeper.app   # flags=0x10002(adhoc,runtime)
gh attestation verify dist/MicKeeper.dmg --repo Roman-tex/MicKeeper
```

The secret search reports matches in prose and variable names (for example "confirm with your password"); each was reviewed by hand.
