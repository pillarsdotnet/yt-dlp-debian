#!/bin/bash
# Fetch upstream's artifacts, verify them through the GPG chain, and assemble
# the orig tarballs.
#
# THIS IS THE STRONGEST VERIFICATION OF ANY PACKAGE IN THIS ESTATE, and it is
# worth saying why, because the others are weaker in ways that are easy to
# mistake for equivalent:
#
#   zellij, ruff, uv   upstream publishes a sha256. Good against a corrupted
#                      download or a silently retagged release. Says nothing
#                      about WHO produced the bytes - the sum sits on the same
#                      server as the artifact, so whoever could replace one
#                      could replace both.
#
#   viu, jujutsu       upstream publishes nothing. The sums in those packages
#                      are what was observed on first fetch, which pins what
#                      was packaged and no more.
#
#   yt-dlp             upstream publishes SHA2-256SUMS and a detached GPG
#                      signature over it. So the chain runs: a key whose
#                      fingerprint is PINNED in this packaging, signing a sums
#                      file, which covers the artifact. Replacing the artifact
#                      now requires the signing key, not merely write access
#                      to the release.
#
# THE FINGERPRINT PIN IS THE PART THAT MATTERS. Upstream's documented procedure
# is to curl public.key from the repository and import it, which trusts
# whatever key is at that URL at the moment you look - trust on first use. This
# script instead checks the imported key against
# debian/upstream/signing-key-fingerprint and REFUSES if it differs, so a
# substituted key is an error rather than a silent success. The pinned value
# was recorded on 2026-11-26:
#
#   AC0CBBE6848D6A873464AF4E57CF65933B5A7581
#   Simon Sawicki (yt-dlp signing key) <contact@grub4k.xyz>
#
# If upstream rotates the key this script fails, and that is correct: a key
# change should be looked at by a person, not absorbed.
set -euo pipefail

version="${1:?usage: $0 <upstream-version>}"
here="$(cd "$(dirname "$0")" && pwd)"
base="https://github.com/yt-dlp/yt-dlp/releases/download/${version}"
fingerprint_file="$here/upstream/signing-key-fingerprint"
expected_fingerprint="$(tr -d '[:space:]' < "$fingerprint_file")"
work="$(mktemp -d)"
# A private keyring, so this never touches the invoking user's own.
export GNUPGHOME="$work/gnupg"
trap 'rm -rf "$work"' EXIT
mkdir -p "$GNUPGHOME"
chmod 700 "$GNUPGHOME"

cd "$work"
for asset in yt-dlp yt-dlp.tar.gz SHA2-256SUMS SHA2-256SUMS.sig; do
    echo "fetching $asset" >&2
    curl -fsSL -o "$asset" "${base}/${asset}"
done

# The key ships with the packaging rather than being fetched, so an ordinary
# rebuild needs no network for it and cannot pick up a different one.
echo "importing the packaged signing key" >&2
gpg --batch --quiet --import "$here/upstream/signing-key.asc"

actual_fingerprint="$(gpg --batch --with-colons --fingerprint \
    | awk -F: '/^fpr:/ {print $10; exit}')"
if [ "$actual_fingerprint" != "$expected_fingerprint" ]; then
    echo "REFUSING: the packaged key is not the pinned one." >&2
    echo "  pinned:   $expected_fingerprint" >&2
    echo "  imported: $actual_fingerprint" >&2
    exit 1
fi
echo "key fingerprint matches the pin" >&2

echo "verifying the signature over SHA2-256SUMS" >&2
if ! gpg --batch --verify SHA2-256SUMS.sig SHA2-256SUMS 2>&1 | grep -q '^gpg: Good signature'; then
    echo "REFUSING: the signature over SHA2-256SUMS did not verify." >&2
    gpg --batch --verify SHA2-256SUMS.sig SHA2-256SUMS >&2 || true
    exit 1
fi
echo "good signature" >&2

echo "verifying the artifacts against the signed sums" >&2
grep -E ' (yt-dlp|yt-dlp\.tar\.gz)$' SHA2-256SUMS > wanted.sha256
sha256sum --check --strict wanted.sha256

cp wanted.sha256 "$here/upstream/checksums"

# The source tarball is the orig: it carries the manual page and the shell
# completions, which the zipapp does not.
cp yt-dlp.tar.gz "$here/../../yt-dlp_${version}.orig.tar.gz"

# The zipapp is published as a bare file, so it has to be wrapped to travel as
# a component tarball.
mkdir -p zipapp && cp yt-dlp zipapp/yt-dlp
tar --sort=name --owner=root:0 --group=root:0 --mtime="@0" \
    -czf "$here/../../yt-dlp_${version}.orig-zipapp.tar.gz" zipapp
echo "wrote ../yt-dlp_${version}.orig.tar.gz and .orig-zipapp.tar.gz" >&2
