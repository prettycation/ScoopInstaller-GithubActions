#!/usr/bin/env bash
# Print the Git tree for a release without checking out or executing upstream code.
set -euo pipefail

die() { echo "$*" >&2; exit 1; }
upstream=https://github.com/ScoopInstaller/GithubActions.git
pin=.github/upstream/revision
old=$(git show "HEAD:$pin")
[[ "$old" =~ ^[0-9a-f]{40}$ ]] || die 'Invalid upstream commit'
current="v$(git show HEAD:version.txt)"
target=${1:-$current}
for tag in "$current" "$target"; do
  [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "Unexpected release name: $tag"
done

fetch_tag() {
  git fetch --quiet --no-tags --no-recurse-submodules "$upstream" "refs/tags/$1" || return 1
  git rev-parse --verify 'FETCH_HEAD^{commit}'
}
# A fresh Actions checkout has no upstream history. Resolve and verify the pin first.
pinned=$(fetch_tag "$current")
[[ "$pinned" == "$old" ]] || die 'Pinned tag moved. Review manually.'
new=$old
if [[ "$target" != "$current" ]]; then
  [[ "$(printf '%s\n' "$current" "$target" | sort -V | tail -1)" == "$target" ]] || die 'Refusing a downgrade'
  new=$(fetch_tag "$target")
  git merge-base --is-ancestor "$old" "$new" || die 'Upstream history diverged. Review manually.'
fi
[[ "v$(git show "$new:version.txt")" == "$target" ]] || die 'Tag and version.txt disagree'

# Only the temporary index changes. All fork maintenance files are under .github.
tmp=$(mktemp -d)
trap 'rm -f "$tmp/index" "$tmp/index.lock" "$tmp/entries" "$tmp/compat.patch" && rmdir "$tmp"' EXIT
export GIT_INDEX_FILE="$tmp/index"
git show HEAD:.github/upstream/compat.patch > "$tmp/compat.patch"
git read-tree HEAD
build_tree() {
  local sha=$1 entry mode path blob
  for path in action.yml action.ps1 src/Action/Issue.psm1 src/Helpers.psm1 tests/run.ps1; do
    git cat-file -e "$sha:$path" || die "Missing upstream file: $path"
  done
  git ls-tree -r -z "$sha" > "$tmp/entries"
  while IFS= read -r -d '' entry; do
    mode=${entry%% *}
    path=${entry#*$'\t'}
    case "$path" in
      .github/*|.release-please-manifest.json|release-please-config.json) continue ;;
      .editorconfig|.gitignore|.psformatrules.psd1|.pslintrules.psd1|.vscode/*.json) ;;
      CHANGELOG.md|LICENSE|README.md|action.ps1|action.yml|version.txt) ;;
      src/*.psm1|tests/*.ps1|lint-pr-title/*.ps1|lint-pr-title/*.md|lint-pr-title/action.yml) ;;
      *) die "Review new upstream path: $path" ;;
    esac
    [[ "$mode" == 100644 && "$path" =~ ^[a-zA-Z0-9_./-]+$ && "$path" != */.* ]] ||
      die "Unexpected file mode or path: $path"
  done < "$tmp/entries"
  git restore --staged --source="$sha" -- . ':!.github' ':!.release-please-manifest.json' ':!release-please-config.json'
  git apply --cached "$tmp/compat.patch"
  blob=$(printf '%s\n' "$sha" | git hash-object -w --stdin)
  git update-index --add --cacheinfo "100644,$blob,$pin"
}
build_tree "$old"
git diff --cached --exit-code --stat HEAD >&2 || die 'The current tree has drifted from the pin and patch'
if [[ "$new" != "$old" ]]; then
  build_tree "$new"
fi
git write-tree
