#!/usr/bin/env bash
# Commits the exported tree (see export.sh) to the public mirror as ONE new
# commit by the pseudonymous identity, and pushes it with a deploy key.
#
#   (PUBLIC_REMOTE_URL overrides the remote, for local tests)
#   PUBLIC_REPO=owner/name PUBLIC_GIT_NAME=… PUBLIC_GIT_EMAIL=… \
#   PUBLIC_TOKEN=… (fine-grained token, Contents: read and write)  or  DEPLOY_KEY="$(cat key)" \
#     .public/push.sh EXPORT_DIR
set -euo pipefail

SRC=${1:?usage: .public/push.sh EXPORT_DIR}
: "${PUBLIC_REPO:?}" "${PUBLIC_GIT_NAME:?}" "${PUBLIC_GIT_EMAIL:?}"
if [ -z "${PUBLIC_TOKEN:-}" ] && [ -z "${DEPLOY_KEY:-}" ]; then
  echo "set PUBLIC_TOKEN (or DEPLOY_KEY) to push to $PUBLIC_REPO" >&2; exit 2
fi
ROOT=$(git rev-parse --show-toplevel)
SHA=$(git -C "$ROOT" rev-parse HEAD)

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [ -n "${PUBLIC_TOKEN:-}" ]; then
  # HTTPS with the token in a header passed through the environment (never in argv or the remote URL).
  remote="https://github.com/${PUBLIC_REPO}.git"
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="http.https://github.com/.extraheader"
  GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$PUBLIC_TOKEN" | base64 | tr -d '\n')"
  export GIT_CONFIG_VALUE_0
else
  remote="git@github.com:${PUBLIC_REPO}.git"
  printf '%s\n' "$DEPLOY_KEY" > "$work/key"
  chmod 600 "$work/key"
  # GitHub's published SSH host key (docs: "GitHub's SSH key fingerprints").
  echo "github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl" > "$work/known_hosts"
  export GIT_SSH_COMMAND="ssh -i $work/key -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=$work/known_hosts"
fi

git clone -q --depth 50 "${PUBLIC_REMOTE_URL:-$remote}" "$work/repo" 2>&1 | grep -v "empty repository" || true
cd "$work/repo"
# Always build on the remote main (whatever its default HEAD), or start it.
if git ls-remote --exit-code --heads origin main >/dev/null 2>&1; then
  git fetch -q --depth 50 origin main
  git checkout -q -B main FETCH_HEAD
else
  git checkout -q --orphan main
fi

# Replace the whole tree with the export (keeps .git only).
find . -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf -- {} +
cp -a "$SRC/." .
git add -A
if git diff --cached --quiet; then echo "public mirror already up to date"; exit 0; fi

# Changelog: subjects of the private commits since the last published one,
# dropped entirely if any of them hits the denylist.
last=$(git log -1 --format=%B 2>/dev/null | sed -n 's/^Source-Commit: //p' || true)
log=""
msg="Initial public version"
if [ -n "$last" ]; then
  msg="Update $(date -u +%Y-%m-%d)"
  if git -C "$ROOT" cat-file -e "$last^{commit}" 2>/dev/null; then
    # Private PR numbers (#12) would link to the wrong things here: drop them.
    log=$(git -C "$ROOT" log --no-merges --format='- %s' -n 40 "$last..HEAD" | sed -E 's/ \(#[0-9]+\)$//' || true)
  fi
fi
if [ -n "$log" ] && printf '%s\n' "$log" | grep -iqEf <(grep -vE '^[[:space:]]*(#|$)' "$ROOT/.public/denylist.txt"); then
  log=""
fi

GIT_AUTHOR_DATE= GIT_COMMITTER_DATE= \
git -c user.name="$PUBLIC_GIT_NAME" -c user.email="$PUBLIC_GIT_EMAIL" -c commit.gpgsign=false \
  commit -q -m "$msg" ${log:+-m "$log"} -m "Source-Commit: $SHA"
git push -q origin main
echo "published $(git rev-parse --short HEAD) to $PUBLIC_REPO"
