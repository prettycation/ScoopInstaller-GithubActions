# Maintaining the Abyss issue handler

This branch follows stable [ScoopInstaller/GithubActions releases](https://github.com/ScoopInstaller/GithubActions/releases). The [revision](revision) records the peeled upstream commit. `version.txt` contains the matching version without the leading `v`.

The [compatibility patch](compat.patch) keeps two changes to upstream behavior.

- Skip the unused Hub install and environment dump.
- Only handle supported package reports. Rebase a hash fix before pushing, abort a conflicted rebase and keep the upstream PR fallback.

## Release updates

[Sync upstream](../workflows/sync-upstream.yml) checks the latest stable release daily at 03:23 UTC and on manual dispatch from the default branch. An open same-repository `sync/upstream-*` PR targeting that branch pauses the job. The workflow needs write access to contents and pull requests and repository permission for Actions to create PRs. It never approves or merges them.

[Replay](replay.sh) verifies the old tag and reconstructs the current tree before accepting a newer descendant. It uses a temporary index. Candidate code stays outside the working tree during publication. A moved tag, changed history, unexpected path or mode, local drift, or failed patch stops the update. Review the error before changing the pin.

Review the linked upstream diff, including changes under `.github/`, `.release-please-manifest.json` and `release-please-config.json`. These files remain under local control. The fork does not publish upstream releases or use the upstream CODEOWNERS team. Port relevant CI changes separately.

Check both jobs in [CI](../workflows/ci.yml). Approve a pending bot PR run when prompted or dispatch CI on the proposed branch if missing. After a reviewed update lands on `abyss`, [Margin](https://github.com/prettycation/margin) can propose its own one-line SHA update. Review it separately because the handler can write directly to the bucket.

## Updating the patch manually

Work in a separate branch with the official release tag fetched from ScoopInstaller/GithubActions. Verify the release commit first. For a new release, restore the managed files from that commit, reapply the patch and resolve any conflicts. Keep fork maintenance files under `.github/`.

From the repository root, stage the two edited modules and regenerate the patch. Use Bash in a checkout created with `git clone -c core.autocrlf=false` to preserve LF line endings.

```bash
tag="v$(cat version.txt)"
git rev-parse --verify "$tag^{commit}" > .github/upstream/revision
git add src/Action/Issue.psm1 src/Helpers.psm1
git diff --cached --binary -U1 --output=.github/upstream/compat.patch "$tag" -- src/Action/Issue.psm1 src/Helpers.psm1
git add .github/upstream/revision .github/upstream/compat.patch
git diff --cached --check
```

Review and commit the full update, including any other managed release files. Then run `bash .github/upstream/replay.sh` against that commit. Its output must match `git rev-parse 'HEAD^{tree}'`. Keep API tokens and live bucket configuration out of local tests.
