# VM evidence for releases

The `release` job in `.github/workflows/ci.yml` publishes a tag `vX.Y.Z` only when
`docs/vm-kanit/vX.Y.Z.md` exists on the tagged commit and:

- contains a line `Sürüm: X.Y.Z` matching the tag,
- contains a line `Karar: GEÇTİ`,
- has no unchecked `- [ ]` items.

## How to produce the file

1. Run every section of [`docs/VM_TEST_CHECKLIST.md`](../VM_TEST_CHECKLIST.md) on a clean
   Windows 10/11 VM, using the release candidate commit.
2. Copy [`SABLON.md`](SABLON.md) to `vX.Y.Z.md`, fill in each item and attach only the
   summary lines of `scripts/vm-verify.ps1` output. Do not paste IP addresses, user names,
   full paths under the user profile or raw service logs.
3. Commit the file through a pull request, merge it, then push the tag from the merged commit.

The gate checks that evidence was recorded; it cannot prove the tests were run. Reviewers
must read the file before approving the pull request that adds it.
