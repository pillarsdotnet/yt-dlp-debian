# yt-dlp-debian

Independent Debian packaging for [yt-dlp](https://github.com/yt-dlp/yt-dlp).

**Currency is a functional requirement here**, which is why this package exists.
Sites change their delivery and obfuscation and the code that reads them changes
with them, so a yt-dlp a few months old is not missing features — it often
cannot download from the sites that changed. The archive's copy was three months
behind when this was written.

## The strongest verification of any package in this estate

Upstream publishes `SHA2-256SUMS` **and a detached GPG signature over it**, so
the chain runs: pinned key fingerprint → signature → sums file → artifact.
Replacing the artifact requires the signing key, not merely write access to the
release.

Compare the others, which are weaker in ways easy to mistake for equivalent:

| package              | verification                                              |
| -------------------- | --------------------------------------------------------- |
| **yt-dlp**           | GPG signature over the sums, key fingerprint pinned       |
| `zellij`, ruff, `uv` | upstream sha256 — sits on the same server as the artifact |
| `viu`, `jujutsu`     | nothing published; sums observed on first fetch           |

**The fingerprint pin is the part that matters.** Upstream's documented
procedure is to `curl public.key` and import it, which trusts whatever key is at
that URL right now. This packaging carries the key and _refuses_ if the imported
fingerprint is not the pinned one:

```text
AC0CBBE6848D6A873464AF4E57CF65933B5A7581
Simon Sawicki (yt-dlp signing key) <contact@grub4k.xyz>
```

If upstream rotates the key the build fails, and that is correct — a key change
should be looked at by a person, not absorbed.

## Why upstream's `zipapp` and not a build from source

Building from source **works** — `make yt-dlp` in the source tarball produces a
runnable `zipapp` offline with nothing but `zip` and `python3`. It is also
**wrong**, and only a file-by-file comparison showed why. Upstream's published
`zipapp` carries six files a source build does not:

```text
yt_dlp_ejs/__init__.py        yt_dlp_ejs/yt/solver/__init__.py
yt_dlp_ejs/_version.py        yt_dlp_ejs/yt/solver/core.min.js
yt_dlp_ejs/yt/__init__.py     yt_dlp_ejs/yt/solver/lib.min.js
```

That is the ECMAScript solver used for YouTube's signature challenges, vendored
from a separate upstream project absent from the source tarball. A source build
therefore ships a yt-dlp that needs an external JavaScript runtime for the thing
people most use it for. The build checks the solver is present.

**Why not a conventional Python package**, as the archive builds: that pins
yt-dlp to the `python3-requests`, `python3-websockets` and `python3-pycryptodome`
versions a release happens to carry, which is part of why the archive lags. The
single `python3` dependency of the `zipapp` is the point.

## A caveat that cuts the other way

This estate's apt pin gives the registry priority 990 against the 500 of `griffo`, so
**the registry's yt-dlp wins even when a third-party build is newer.** For most
packages that is the intent. For this one, falling behind is functional
breakage, and the pin removes the accidental safety net of someone else's newer
build.

There is no clever fix: an exception would reintroduce the dependency being
removed. The answer is to keep it current — `uscan --report`, then
`debian/orig-source.sh`. This is the package in the estate most worth checking
often.

## Building

```sh
./debian/orig-source.sh 2026.11.23   # fetch, verify GPG chain, both origs
dpkg-buildpackage -us -uc -b
```
