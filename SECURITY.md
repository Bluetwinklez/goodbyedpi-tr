# Security policy

## Reporting

Report vulnerabilities privately through **Security → Report a vulnerability** on GitHub. Do not post exploit details, IP addresses or logs in public issues. Only the latest release is supported.

## What this tool does with elevated rights

GoodbyeDPI-TR runs as Administrator. It installs:

- a Windows service `GoodbyeDPI-TR` (LocalSystem) running the upstream `goodbyedpi.exe`, which loads the WinDivert kernel driver;
- a scheduled task `GoodbyeDPI-TR Bekci` running as SYSTEM every 15 minutes, at boot and on a network event;
- files under `C:\Program Files\GoodbyeDPI-TR` (binaries, settings, lists, logs).

Anything that can change those files, or the lists the task downloads, can influence code or traffic handling that runs as SYSTEM. The threat model below is built around that.

## Threat model

| Threat | Mitigation | Residual risk |
|---|---|---|
| Tampered GoodbyeDPI download | The archive and every extracted file are checked against pinned SHA-256 hashes before use. | The pinned upstream release itself is trusted. |
| Standard user modifies settings or binaries used by SYSTEM | Everything lives under Program Files (admin-only write). Uninstall refuses to delete when the install path or anything under it is a junction or reparse point. The operation lock file (`GoodbyeDPI-TR.lock`) is created with SYSTEM/Administrators-only permissions so a standard user cannot hold it open and block the watchdog. | An administrator account is fully trusted. |
| Malicious list update (`raw.githubusercontent.com`) | Lists are parsed as domain names only (strict regex); options, paths and URLs are rejected. A failed or empty update keeps the previous list. | Whoever controls the `main` branch controls which domains are bypassed. Domain lists cannot execute code. |
| Command-line injection into the service | Profiles come from a fixed table; DNS settings are validated as IP + port; the service command is rebuilt from validated fields only. | — |
| Curl argument injection from user input | Targets must be bare domain names or IPs; download URLs must be strict `https://`. `--disable` ignores user curlrc; downloads only follow HTTPS redirects. | — |
| Same-user medium-integrity process (UAC is not a security boundary; defence in depth) | Install, legacy-data and shortcut paths come from the Windows known-folder registry, not from `ProgramFiles`/`ProgramData`, which `HKCU\Environment` can override for elevated processes. The module search path is reset to system folders before any command runs. Elevated runs keep the release-check cache in the admin-only data folder. User-folder writes check for junctions/symlinks first. | `hiz -Kaydet` and `kaldir -Temizle` still write/delete in `%LOCALAPPDATA%\GoodbyeDPI-TR` when elevated; a process racing a junction swap between the check and the write can redirect them. Run `hiz -Kaydet` unelevated where possible. |
| Hijacked launcher via current directory | `GoodbyeDPI-TR.cmd` calls `powershell.exe` and `net.exe` by absolute path. | The `.cmd` and `.ps1` must come from a trusted release ZIP (verify it against `SHA256SUMS.txt`). |
| Interference with other DPI tools | The tool never stops or deletes foreign GoodbyeDPI processes or other tools' WinDivert registrations. | Running two WinDivert tools at once is unsupported. |
| Privacy leaks | `rapor` contains no IP, user name, full path, target domain or raw log. DNS queries for listed domains go to the selected resolver. See README "Privacy". | Your ISP still sees IP addresses you connect to; this is not a VPN. |
| Kernel driver detection by anti-cheat | Documented in the VM checklist (section 8); not bypassed. | Some games may refuse to start while WinDivert is loaded. |
| Release tampering | Releases are built by CI from a tag, with a SHA-256 file. Publishing requires recorded Windows VM evidence (`docs/vm-kanit/`). | Build provenance attestation is not yet enabled (see below). |

## Out of scope

- Bypassing CAPTCHA, bot checks or anti-cheat systems.
- Attacks by a user who already has Administrator rights.
- Vulnerabilities in upstream GoodbyeDPI or WinDivert (report those upstream).

## Not yet implemented

- **Build provenance attestation** (`actions/attest-build-provenance`): deferred because the action must be pinned to a reviewed commit SHA and that review has not been done. Until then, verify downloads against the `SHA256SUMS.txt` published with the release.
- **System-wide DNS-over-HTTPS configuration**: deliberately not done; the tool does not change system DNS settings.

## Maintainer settings

These are configured in GitHub settings, not in code:

- Branch protection on `main`: require a pull request and the `test` and `gitleaks` checks; block force pushes and deletion.
- Dependabot security updates, secret scanning and push protection enabled.

See [SECURITY_AUDIT.md](SECURITY_AUDIT.md) for the last repository audit.
