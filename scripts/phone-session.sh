#!/usr/bin/env bash
# A phone driven from outside. Orders come in, and pictures go out, through this run's pre-release, both age-encrypted:
# the orders for a key made on this machine for this run only, the answers for $RECIPIENT. The public log shows counters only.
set -u
api="repos/$GITHUB_REPOSITORY"; work=$RUNNER_TEMP/phone; mkdir -p "$work"; cd "$work" || exit 1
age-keygen -o key.txt 2>/dev/null; pub=$(age-keygen -y key.txt)
id=$(gh api -X POST "$api/releases" -f tag_name="phone-$GITHUB_RUN_ID" -f target_commitish="$GITHUB_SHA" -f name="Phone session $GITHUB_RUN_ID" \
  -f body="key $pub" -F prerelease=true --jq .id)
echo "session open"
export PATH="$ANDROID_HOME/platform-tools:$PATH"
end=$(( $(date +%s) + MINUTES * 60 )); last=0
while [ "$(date +%s)" -lt $end ]; do
  sleep 5
  gh api "$api/releases/$id" --jq .body > body.txt 2>/dev/null || continue
  n=$(sed -n 's/^order \([0-9]\+\)$/\1/p' body.txt | head -1); [ -n "$n" ] && [ "$n" -gt "$last" ] || continue
  last=$n
  sed -n '/BEGIN AGE/,/END AGE/p' body.txt | tr -d '\r' | age -d -i key.txt > order.sh 2>/dev/null || { echo "order $n not readable"; continue; }
  rm -rf out; mkdir out
  OUT=$work/out timeout 900 bash order.sh > out/log.txt 2>&1; rc=$?
  tar -czf - -C out . | age -r "$RECIPIENT" -o "answer-$n.age"
  gh release upload "phone-$GITHUB_RUN_ID" "answer-$n.age" --clobber -R "$GITHUB_REPOSITORY" >/dev/null 2>&1 || echo "answer $n not sent"
  echo "order $n done ($rc)"
  [ -f stop ] && break
done
echo "session closed"
