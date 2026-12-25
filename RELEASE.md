# Release Checklist

## Before the release

- [ ] All relevant PRs merged into `develop`
- [ ] CI green on `develop`
- [ ] The App Store certificate is valid (it lasts one year). If it has expired or expires within 30 days, see "Renewing the signing certificate"
- [ ] Update `fastlane/metadata/de-DE/release_notes.txt`
- [ ] Update `fastlane/metadata/en-US/release_notes.txt`
- [ ] Update `CHANGELOG.md` — rename "Unreleased" to `v X.Y.Z — YYYY-MM-DD`, add empty "Unreleased" section
- [ ] Bump `MARKETING_VERSION` in `Wurstfinger.xcodeproj/project.pbxproj` (all targets)
- [ ] Verify version bump: `grep MARKETING_VERSION Wurstfinger.xcodeproj/project.pbxproj`
- [ ] Commit: `Bump version to X.Y.Z`
- [ ] Push `develop`

## Create the release

- [ ] Merge `develop` → `main`: `git checkout main && git merge develop --no-edit`
- [ ] Push `main`
- [ ] Tag: `git tag vX.Y.Z && git push origin vX.Y.Z`
- [ ] Create GitHub release: `gh release create vX.Y.Z --title "vX.Y.Z" --notes "..."`
- [ ] Verify `vX.Y.Z` is marked as "Latest": `gh release list --limit 3`
  - If not: `gh release edit vX.Y.Z --latest`

## After the release

- [ ] Verify App Store Release workflow succeeds: `gh run list --workflow="App Store Release" --limit 3`
- [ ] Check App Store Connect: correct version, release notes, and build
- [ ] Switch back to `develop`: `git checkout develop`
- [ ] As soon as Apple approves the version: bump `MARKETING_VERSION` on `develop` to the next version (all targets). App Store Connect takes no further builds for an approved version, so the nightly TestFlight upload fails until then

## Troubleshooting

### Fastlane fails with "version number has been previously used"

The `MARKETING_VERSION` bump is missing from the Xcode project. Verify with:

```bash
grep MARKETING_VERSION Wurstfinger.xcodeproj/project.pbxproj
```

Fix, commit, then see "Re-running a failed release".

### Re-running a failed release

After fixing the problem on the release commit's branch, move the tag to the fixed commit and start the workflow **for that tag**:

```bash
git tag -f vX.Y.Z && git push -f origin vX.Y.Z
gh workflow run appstore-release.yml --ref vX.Y.Z
```

Do not use "Re-run jobs" after a fix: it builds the original commit again. A dispatch without `--ref` would build `develop`; the workflow refuses that, because it only accepts a tag that matches `MARKETING_VERSION`.

### Renewing the signing certificate

A build that stops with "Your certificate … is not valid" needs a new certificate. Start the workflow by hand:

```bash
gh workflow run renew-signing.yml --ref develop
```

It creates a new certificate if the stored one has expired or expires within 30 days, creates new profiles for the app and the keyboard, and replaces the files in the match repository. It never revokes a certificate. If the stored certificate is still valid, the run deletes its two profiles at Apple before it creates the new ones. Should that fail halfway, start the workflow again. The App Store Connect API key needs permission to create certificates, and `MATCH_GIT_BASIC_AUTHORIZATION` needs write access to the match repository.

If the run fails after Apple has issued a certificate, look for the certificate's ID in `certs/distribution` of the match repository. If it is there, start the workflow again. If it is missing, the push failed and the private key is lost: revoke that certificate in the Apple Developer portal, fix the access, then start the workflow again.

### App Store Connect asks to "select a build"

The release lane uploads the build it has just made, and the build can only be selected once App Store Connect has finished processing it. Check its status under TestFlight, then select it by hand on the version page.

Do not pass `build_number` to `upload_to_app_store`: that option selects a build that is already uploaded and skips uploading the new one.

### Build shows "missing compliance" in App Store Connect

The `ITSAppUsesNonExemptEncryption` flag must be set in both the host app and the keyboard extension. The host app uses `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` in the Xcode build settings (no separate Info.plist). The keyboard extension is set via Fastlane in the Fastfile.

### Wrong release notes in App Store Connect

Fastlane reads from `fastlane/metadata/*/release_notes.txt`. Update them before creating the release. If already submitted, edit directly in App Store Connect or re-run the workflow after fixing.

### Wrong release marked as "Latest" on GitHub

```bash
gh release edit vX.Y.Z --latest
```
