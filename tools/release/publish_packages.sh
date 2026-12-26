#!/bin/bash
# Sign and publish build/packages (tools/release/build_packages.sh) as a new release of the
# enzimos-mobile pacman repository, then wait until phones can download it.
#
#   ENZ_MOBILE_PACMAN_KEY=<the mobile pacman key directory> tools/release/publish_packages.sh
#
# The key directory (kept by the release operator, never in a repository) holds gnupg/,
# passphrase and fingerprint. The release goes to enz1m/enzimos-mobile-arch-release (a GitHub
# Release with repository.tar.gz and its signature); its workflow verifies and delivers it. Its
# packages are recorded in release/mobile-packages.tsv: commit that file afterwards.
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT=$PWD
KEY=${ENZ_MOBILE_PACMAN_KEY:?set ENZ_MOBILE_PACMAN_KEY to the mobile pacman key directory}
RELEASE_REPO=${ENZ_MOBILE_RELEASE_REPO:-$ROOT/../../release/enzimos-mobile-arch-release}
UPLOAD=https://mobile-packages-upload.enzim.dev
PUBLIC=https://mobile-packages.enzim.dev/enzimos-mobile/aarch64
TRUSTED=E3F30813AD75A570560223CFD7043C9CAA482C68
PKGS=$ROOT/build/packages
die() { echo "error: $*" >&2; exit 1; }

[ -f "$PKGS/plan.tsv" ] || die "no build/packages (tools/release/build_packages.sh)"
[ -f "$RELEASE_REPO/tools/repo_release.py" ] || die "no release checkout at $RELEASE_REPO (ENZ_MOBILE_RELEASE_REPO)"
FPR=$(cat "$KEY/fingerprint")
[ "$FPR" = $TRUSTED ] || die "the key in $KEY isn't the mobile pacman release key"
STAMP=$(awk -F'\t' '$5 == "new" {n=split($2, v, "."); print v[n]}' "$PKGS/plan.tsv" | sort -u | tail -1)
[ -n "$STAMP" ] || die "nothing new to publish"
TAG=mobile-$STAMP
# a program or driver whose libraries the current system lacks would fail on every phone
python3 "$ROOT/tools/release/check_libs.py" "$PKGS" || die "missing libraries: rebuild those files against the current system first"
OUT=$ROOT/build/release-pacman/$TAG
[ -e "$OUT" ] && die "$OUT exists: this release was assembled already"
mkdir -p "$OUT/snapshot"
SNAP=$OUT/snapshot

sign() {
  gpg --homedir "$KEY/gnupg" --batch --yes --pinentry-mode loopback --passphrase-file "$KEY/passphrase" \
    --local-user "$FPR" --detach-sign --output "$1.sig" "$1"
}

echo "Release $TAG"
# every package of the release: new ones signed now, unchanged ones with their published signature
while IFS=$'\t' read -r name ver hash file state; do
  cp "$PKGS/$file" "$SNAP/"
  if [ "$state" = same ]; then cp "$PKGS/$file.sig" "$SNAP/"; else sign "$SNAP/$file"; fi
  gpgv --keyring "$KEY/release-key.gpg" "$SNAP/$file.sig" "$SNAP/$file" 2>/dev/null || die "bad signature on $file"
done < "$PKGS/plan.tsv"
(cd "$SNAP" && repo-add -q --include-sigs enzimos-mobile.db.tar.gz ./*.pkg.tar.zst)
for db in db files; do
  sign "$SNAP/enzimos-mobile.$db.tar.gz"
  ln -sf "enzimos-mobile.$db.tar.gz.sig" "$SNAP/enzimos-mobile.$db.sig"
done
# the release builds on the receiver's active one; packages already there aren't sent again
PARENT=$(curl -fsS "$UPLOAD/api/v1/current" | jq -er .release)
PUBLISHED=()
if curl -fsS -o "$OUT/published.db" "$PUBLIC/enzimos-mobile.db"; then PUBLISHED=(--published-db "$OUT/published.db"); fi
python3 "$RELEASE_REPO/tools/repo_release.py" bundle --signer "$KEY/gnupg" --key "$FPR" \
  --passphrase-file "$KEY/passphrase" --repository "$SNAP" --parent "$PARENT" "${PUBLISHED[@]}" \
  --output "$OUT/repository.tar.gz"
echo "  bundle: $(du -h "$OUT/repository.tar.gz" | cut -f1), parent ${PARENT:0:12}"

gh release create "$TAG" --repo enz1m/enzimos-mobile-arch-release --target main \
  --title "enzimOS Mobile $STAMP" --notes "$(awk -F'\t' '{printf "- %s %s%s\n", $1, $2, ($5 == "same" ? " (unchanged)" : "")}' "$PKGS/plan.tsv")" \
  "$OUT/repository.tar.gz" "$OUT/repository.tar.gz.sig" >/dev/null
echo "  published $TAG; waiting for its delivery"

# delivered: the public database lists exactly this release's packages
want=$(awk -F'\t' '{print $1"-"$2}' "$PKGS/plan.tsv" | sort)
for i in $(seq 1 90); do
  sleep 20
  curl -fsS -o "$OUT/live.db" "$PUBLIC/enzimos-mobile.db?t=$(date +%s)" 2>/dev/null || continue
  have=$(tar -tzf "$OUT/live.db" 2>/dev/null | sed -n 's#^\([^/]*\)/$#\1#p' | sed 's/-[^-]*$//' | sort)
  if [ "$have" = "$want" ]; then
    curl -fsS -o "$OUT/live.db.sig" "$PUBLIC/enzimos-mobile.db.sig?t=$(date +%s)"
    gpgv --keyring "$KEY/release-key.gpg" "$OUT/live.db.sig" "$OUT/live.db" 2>/dev/null || die "the live database's signature doesn't verify"
    # (every new package downloadable)
    while IFS=$'\t' read -r name ver hash file state; do
      curl -fsSI "$PUBLIC/$file" >/dev/null || die "$file isn't downloadable"
    done < "$PKGS/plan.tsv"
    mkdir -p release
    { echo "# The packages of the last enzimos-mobile release: name, version, files hash (tools/release/build_packages.sh)"
      cut -f1-3 "$PKGS/plan.tsv"; } > release/mobile-packages.tsv
    echo "  live: $(echo "$want" | wc -l) packages; release/mobile-packages.tsv updated (commit it)"
    exit 0
  fi
done
die "the release wasn't live after 30 minutes: check the workflow (gh run list --repo enz1m/enzimos-mobile-arch-release)"
