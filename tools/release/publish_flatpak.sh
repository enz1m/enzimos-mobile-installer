#!/bin/bash
# Sign and publish refs from an unsigned Flatpak repository to the enzimos-mobile Flatpak channel
# (enz1m/enzimos-mobile-flatpak-repo: a GitHub Release its workflow delivers), then wait until clients
# see them.
#
#   ENZ_MOBILE_FLATPAK_KEY=<the mobile flatpak key directory> \
#     tools/release/publish_flatpak.sh <unsigned repo> [--runtime <ref>]… [<app id>]…
#
# Apps and runtimes must be approved first: in the release checkout's deploy/approved-apps.json
# (committed) and installed on the receiver (/etc/enzimos-mobile-flatpak/approved-apps.json).
# The key directory (the release operator's, never in a repository) holds gnupg/, passphrase and
# fingerprint.
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT=$PWD
KEY=${ENZ_MOBILE_FLATPAK_KEY:?set ENZ_MOBILE_FLATPAK_KEY to the mobile flatpak key directory}
REL=${ENZ_MOBILE_FLATPAK_REPO:-$ROOT/../../release/enzimos-mobile-flatpak-repo}
UPLOAD=https://mobile-flatpak-upload.enzim.dev
TRUSTED=FA18271DB0151C49404B975FCFC560D5A2825A22
SRC=$(cd "${1:?unsigned repository}" && pwd); shift
die() { echo "error: $*" >&2; exit 1; }
[ "$(cat "$KEY/fingerprint")" = $TRUSTED ] || die "the key in $KEY isn't the mobile flatpak release key"
[ -x "$REL/enzflat" ] || die "no release checkout at $REL (ENZ_MOBILE_FLATPAK_REPO)"
TAG=mobile-flatpak-$(date -u +%Y%m%d%H%M)
OUT=$ROOT/build/release-flatpak/$TAG
mkdir -p "$OUT"

# the signing key unlocked in its agent for this run only
signer=$KEY/gnupg
grip=$(gpg --homedir "$signer" --batch --with-colons --with-keygrip --list-secret-keys "$TRUSTED" | awk -F: '$1=="grp" && !seen++ {print $10}')
[ -n "$grip" ] || die "no secret key in $signer"
gpgconf --homedir "$signer" --launch gpg-agent
preset="$(gpgconf --list-dirs libexecdir)/gpg-preset-passphrase"
"$preset" --homedir "$signer" --preset "$grip" < "$KEY/passphrase"
# (afterwards the agent goes, and the unlocked key with it)
trap 'gpgconf --homedir "$signer" --kill gpg-agent' EXIT

base=$UPLOAD/api/v1/current/bundle.tar.gz
curl -fsS "$base" -o "$OUT/base.tar.gz"
curl -fsS "$base.asc" -o "$OUT/base.tar.gz.asc"
(cd "$REL" && ./enzflat release "$@" --arch aarch64 --source-repository "$SRC" \
  --base "$OUT/base.tar.gz" --base-url "$UPLOAD/repo/" \
  --signer "$signer" --keyring deploy/release-key.gpg --output "$OUT/repository.tar.gz")
gpgv --keyring "$REL/deploy/release-key.gpg" "$OUT/repository.tar.gz.asc" "$OUT/repository.tar.gz" 2>/dev/null \
  || die "the release's signature doesn't verify"
gh release create "$TAG" --repo enz1m/enzimos-mobile-flatpak-repo --target main --title "enzimOS Mobile Flatpak $TAG" \
  --notes "$*" "$OUT/repository.tar.gz" "$OUT/repository.tar.gz.asc" >/dev/null
echo "published $TAG; waiting for its delivery"

# delivered: the public summary lists every published ref
want=$(for a in "$@"; do case $a in runtime/*) echo "$a";; -*) ;; *) echo "app/$a/aarch64/alpha";; esac; done | sort -u)
ostree init --repo="$OUT/check" --mode=archive
ostree remote add --repo="$OUT/check" --no-gpg-verify live https://mobile-flatpak.enzim.dev/repo/
for _ in $(seq 1 60); do
  sleep 20
  have=$(ostree remote refs --repo="$OUT/check" live 2>/dev/null || true)
  ok=1
  for r in $want; do printf '%s\n' "$have" | grep -qx "live:$r" || ok=0; done
  [ $ok = 1 ] && { echo "live: $(echo "$want" | wc -l) refs"; rm -rf "$OUT/check"; exit 0; }
done
die "not live after 20 minutes: gh run list --repo enz1m/enzimos-mobile-flatpak-repo"
