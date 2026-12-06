#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yuma Kakei <yumasansansan@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# This file is part of kulms-extension-fuzz. The SPDX lines name its copyright
# holder and its license, in the machine-readable form of the REUSE
# specification: the GNU General Public License, version 3 or any later version
# (LICENSES/GPL-3.0-or-later.txt).
#
#   ci/carry-over.sh [--only <targets>] <corpora> [<crashes>]
#
# Fetches into <corpora> the corpora that the last decided run of fuzz.yml
# grew and kept as artifacts, and, given <crashes>, the inputs that failed in
# it: the last run that fuzzed at all, which is one the schedule or a hand
# started, and that passed or failed. Without such a run, or with nothing
# kept, it says so and leaves the directories empty. An artifact the run kept
# that cannot be downloaded stops it with an error. fuzz.yml carries on from
# them; ci.yml counts what the corpora reach (ci/coverage.sh).
#
# A run keeps each target's corpus and failed inputs as artifacts of their
# own (fuzz-corpora-<target>, fuzz-crashes-<target>), and the runs until
# 2026-10-14, which fuzzed the targets one after another in one job, kept all
# the targets' in one (fuzz-corpora, fuzz-crashes), a directory for each
# target in it: this takes the targets' directories from whichever the run
# has. --only takes the targets named (joined by commas) and leaves the
# others alone, fetching no other target's artifact, so that a job that
# fuzzes one target carries along nothing that another grows.
#
# It needs gh, a token that may read the repository's actions (GH_TOKEN), and
# the repository (GITHUB_REPOSITORY, which GitHub sets; elsewhere, the one gh
# finds here).
set -euo pipefail

only=
if [ "${1:-}" = --only ]; then
  if [ -z "${2:-}" ]; then echo "error: --only takes the names of targets, joined by commas" >&2; exit 2; fi
  only=$2
  shift 2
fi
corpora=$1
crashes=${2:-}
repo=${GITHUB_REPOSITORY:-$(gh repo view --json nameWithOwner --jq .nameWithOwner)}

mkdir -p "$corpora"
if [ -n "$crashes" ]; then
  mkdir -p "$crashes"
fi
last=$(gh run list --repo "$repo" --workflow fuzz.yml --branch main \
  --status completed --limit 20 --json conclusion,databaseId,event \
  --jq '[.[] | select(.event == "schedule" or .event == "workflow_dispatch")
             | select(.conclusion == "success" or .conclusion == "failure")][0].databaseId // empty')
if [ -z "$last" ]; then
  echo "No earlier run: the corpus starts from the seed inputs."
  exit 0
fi
echo "Carrying over from run $last."

kept=$(mktemp -d)
trap 'rm -rf "$kept"' EXIT

# Moves into `into` the directories of the targets wanted that the artifacts
# downloaded under `from` hold, each artifact in a directory of its own name.
gather() {
  local from=$1 into=$2 artifact dir target
  shopt -s nullglob
  for artifact in "$from"/*/; do
    for dir in "$artifact"*/; do
      target=$(basename "$dir")
      if [ -n "$only" ] && [[ ",$only," != *",$target,"* ]]; then
        continue
      fi
      mkdir -p "$into/$target"
      cp -R "$dir." "$into/$target/"
    done
  done
  shopt -u nullglob
}

# The artifacts the run kept, by name, asked of the API before any is
# fetched: an artifact the run did not keep (or that has expired) is told
# apart from one whose download fails. Until 2026-12-06 a download that
# failed was taken for an artifact not kept, and on 2026-12-03 and 2026-12-05,
# when GitHub refused the downloads ("HTTP 503: Egress is over the account
# limit"), the jobs of popup and of background-message fuzzed without the
# inputs that had failed before, which still failed, and passed.
names=$(gh api --paginate "repos/$repo/actions/runs/$last/artifacts" --jq '.artifacts[] | select(.expired | not) | .name')

# Whether the artifact `name` is one of `kind` (fuzz-corpora, fuzz-crashes)
# wanted: the old one of all the targets, or one of a target wanted.
wanted() {
  local name=$1 kind=$2 target
  [ "$name" = "$kind" ] && return 0
  target=${name#"$kind"-}
  [ "$target" != "$name" ] || return 1
  [ -z "$only" ] || [[ ",$only," == *",$target,"* ]]
}

# Fetches the artifacts of `kind` wanted, each into a directory of its own
# name under `dir`, and says how many it fetched. A download that fails is
# tried twice more, and then fails, which stops the script (set -e, the count
# being taken into a variable): a job must not go on without what the run
# kept for it.
fetch() {
  local kind=$1 dir=$2 name try count=0
  while IFS= read -r name; do
    if [ -z "$name" ] || ! wanted "$name" "$kind"; then continue; fi
    for try in 1 2 3; do
      if gh run download "$last" --repo "$repo" --dir "$dir/$name" --name "$name" >&2; then break; fi
      if [ "$try" -eq 3 ]; then
        echo "error: the artifact $name of run $last could not be downloaded; the job stops rather than go on without it" >&2
        exit 1
      fi
      sleep $((try * 30))
    done
    count=$((count + 1))
  done <<< "$names"
  echo "$count"
}

fetched=$(fetch fuzz-corpora "$kept/corpora")
if [ "$fetched" -gt 0 ]; then
  gather "$kept/corpora" "$corpora"
else
  echo "Run $last kept no corpus: the corpus starts from the seed inputs."
fi
if [ -n "$crashes" ]; then
  fetched=$(fetch fuzz-crashes "$kept/crashes")
  if [ "$fetched" -gt 0 ]; then
    gather "$kept/crashes" "$crashes"
  else
    echo "Run $last kept no inputs that failed."
  fi
fi
