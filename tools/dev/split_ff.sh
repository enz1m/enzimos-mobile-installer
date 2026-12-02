#!/bin/bash
# split_ff.sh <prefix> <branch>: fast-forward a fork's split branch with the commits made under
# <prefix> since its last import (same trees, authors, dates and messages as git subtree split).
set -e
P=$1; B=$2
imp=$(git log --format=%H --grep="git-subtree-dir: $P\$" -1)
splitp=$(git log --format=%B -1 $imp | sed -n 's/^git-subtree-split: //p')
old=$(git rev-parse $B)
git merge-base --is-ancestor $splitp $old || { echo "$B doesn't contain the import's split $splitp"; exit 1; }
# replayed from the import's split point: the same commits again for those already on the branch
prev=$splitp
n=0
for c in $(git rev-list --reverse --first-parent $imp..HEAD -- $P); do
  t=$(git rev-parse $c:$P)
  [ "$t" = "$(git rev-parse $prev^{tree})" ] && continue
  prev=$(GIT_AUTHOR_NAME="$(git log -1 --format=%an $c)" GIT_AUTHOR_EMAIL="$(git log -1 --format=%ae $c)" GIT_AUTHOR_DATE="$(git log -1 --format=%ad --date=raw $c)" \
    GIT_COMMITTER_NAME="$(git log -1 --format=%cn $c)" GIT_COMMITTER_EMAIL="$(git log -1 --format=%ce $c)" GIT_COMMITTER_DATE="$(git log -1 --format=%cd --date=raw $c)" \
    git commit-tree $t -p $prev -m "$(git log -1 --format=%B $c)")
  n=$((n+1))
done
[ "$(git rev-parse $prev^{tree})" = "$(git rev-parse HEAD:$P)" ] || { echo "$B: tree mismatch, left alone"; exit 1; }
if [ "$prev" = "$old" ]; then echo "$B: up to date"; exit 0; fi
git merge-base --is-ancestor $old $prev || { echo "$B has commits of its own beyond the import: left alone"; exit 1; }
git branch -f $B $prev; echo "$B: $(git rev-list --count $old..$prev) new commits, tree = HEAD:$P"
