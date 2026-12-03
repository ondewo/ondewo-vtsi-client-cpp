#!/bin/sh
# Proves that the GitHub release of a version is what consumers will get:
#   1. the release exists and its body (the RELEASE.md notes) is not empty,
#   2. the release archive <library>-<version>-<platform>.tar.gz AND its .sha256 are attached -
#      `make build_gh_release` attaches both in the `gh release create` that publishes the release,
#      so a published release without them is a broken one and fails here at once,
#   3. both download, and `sha256sum -c` accepts the archive against the checksum next to it.
#
# `make release_verify` pipes it into the pinned gh image (GH_IMAGE), so the release host needs no
# gh and no sha256sum of its own.
#
# Usage: verify_release_asset.sh <version> <owner/repo> <library name>
# Needs gh, sha256sum and GH_TOKEN in the environment. Read-only: it changes nothing on GitHub.
set -eu

version="${1:?usage: verify_release_asset.sh <version> <owner/repo> <library name>}"
repo="${2:?usage: verify_release_asset.sh <version> <owner/repo> <library name>}"
library="${3:?usage: verify_release_asset.sh <version> <owner/repo> <library name>}"

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

# 1. The release and its notes. `gh release create -n ""` would have published an empty body.
body="$(gh release view "${version}" --repo "${repo}" --json body --jq .body)" \
  || fail "cannot read the GitHub release ${version} of ${repo} (see the gh error above)"
printf '%s' "${body}" | grep -q '[^[:space:]]' || fail "the GitHub release ${version} has an empty body"
echo "release ${version} exists and carries release notes"

# 2. Both assets. The archive name carries the platform, so it is matched by prefix.
names="$(gh release view "${version}" --repo "${repo}" --json assets --jq '.assets[].name')" \
  || fail "cannot list the assets of release ${version} (see the gh error above)"
archive=""
for name in ${names}; do
  case "${name}" in
    "${library}-${version}-"*.tar.gz) archive="${name}" ;;
  esac
done
[ -n "${archive}" ] && printf '%s\n' "${names}" | grep -Fxq "${archive}.sha256" \
  || fail "release ${version} lacks ${library}-${version}-<platform>.tar.gz or its .sha256 (make build_gh_release attaches both)"
echo "attached: ${archive} + ${archive}.sha256"

# 3. Download what a consumer downloads and check it against the published checksum.
workdir="$(mktemp -d)"
trap 'rm -rf "${workdir}"' EXIT INT TERM
gh release download "${version}" --repo "${repo}" --pattern "${archive}" --pattern "${archive}.sha256" --dir "${workdir}" \
  || fail "cannot download the assets of release ${version} (see the gh error above)"
(cd "${workdir}" && sha256sum -c "${archive}.sha256") \
  || fail "${archive} does not match the published ${archive}.sha256"
echo "release ${version} verified: notes present, ${archive} downloads and matches its sha256"
