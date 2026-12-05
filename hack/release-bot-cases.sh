#!/usr/bin/env bash
# The `release-bot` step of check.yaml's `pins` job: a caller reaches the
# shared auto-release.yaml only by `@<40-hex sha> # vX.Y.Z`, and never by a
# path inside its own repository. The release bot's issuer grant matches the
# called workflow's ref with a glob that does not cross a `/`, so a branch, a
# tag, a short sha or a local call is refused at the token exchange, after
# the run has started (ci-workflows#314).
#
# The rule is the `run:` body of that step; this runs it as written, in a
# scratch checkout holding one fixture caller at a time. A guard that cannot
# fail checks nothing, so every refusal has a paired accepting case, and each
# rule is removed in turn and must turn a case red.
#
#   hack/release-bot-cases.sh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
wf="$root/.github/workflows/check.yaml"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0

ok()  { echo "ok    $1"; }
bad() { echo "FAIL  $1"; fail=1; }

body="$tmp/release-bot.sh"
yq '.jobs.pins.steps[] | select(.id == "release-bot") | .run' "$wf" >"$body"
[ -s "$body" ] || { echo "no step with id release-bot in the pins job"; exit 1; }
grep -q '>>> release-bot' "$body" || { echo "the step has no '>>> release-bot' marker"; exit 1; }

sha=0123456789abcdef0123456789abcdef01234567
shared=truvity/ci-workflows/.github/workflows/auto-release.yaml

# caller <file under .github/workflows> <uses value + trailing text> -> a job
# that calls it, in a fresh checkout dir printed on stdout
checkout() { # <name>
  local d="$tmp/co-$1"; rm -rf "$d"; mkdir -p "$d/.github/workflows"; echo "$d"
}
caller() { # <dir> <file> <line of the job>
  printf 'name: x\non: push\njobs:\n  tag:\n    %s\n' "$3" >"$1/.github/workflows/$2"
}

# run_block <dir> <repository> -> output; returns the block's status
run_block() {
  (cd "$1" && env -i PATH="$PATH" REPOSITORY="$2" bash "$3")
}

n=0
# case_ <name> <expect: pass|fragment> <script> <repository> <file> <job line>
case_() {
  local name=${1# } want=$2 script=$3 repo=$4 file=$5 line=$6 d out rc=0
  n=$((n + 1)); d=$(checkout "$n")
  caller "$d" "$file" "$line"
  out=$(run_block "$d" "$repo" "$script" 2>&1) || rc=$?
  if [ "$want" = pass ]; then
    if [ "$rc" = 0 ]; then ok "$name: passes"; else bad "$name: refused (rc=$rc), wanted a pass"; sed 's/^/      /' <<<"$out" | tail -3; fi
  else
    if [ "$rc" != 0 ] && grep -qF -- "$want" <<<"$out"; then ok "$name: refused ($want)"
    else bad "$name: rc=$rc, wanted a refusal naming '$want'"; sed 's/^/      /' <<<"$out" | tail -3; fi
  fi
}

all_cases() { # <script> <label>
  local s=$1 l=$2 r=acme/ledger
  # R1: the shared workflow, pinned.
  case_ "$l sha and version comment" pass "$s" $r ci.yaml "uses: $shared@$sha # v7.3.0"
  case_ "$l sha, version comment with a double space" pass "$s" $r ci.yaml "uses: $shared@$sha  # v10.0.12"
  case_ "$l quoted value" pass "$s" $r ci.yaml "uses: \"$shared@$sha\" # v7.3.0"
  case_ "$l as a step" pass "$s" $r ci.yaml "- uses: $shared@$sha # v7.3.0"
  case_ "$l .yml file" pass "$s" $r ci.yml "uses: $shared@$sha # v7.3.0"
  case_ "$l branch ref" "unpinned" "$s" $r ci.yaml "uses: $shared@master # v7.3.0"
  case_ "$l full branch ref" "unpinned" "$s" $r ci.yaml "uses: $shared@refs/heads/master"
  case_ "$l tag" "unpinned" "$s" $r ci.yaml "uses: $shared@v7.3.0"
  case_ "$l short sha" "unpinned" "$s" $r ci.yaml "uses: $shared@0123456 # v7.3.0"
  case_ "$l 39 hex" "unpinned" "$s" $r ci.yaml "uses: $shared@${sha:0:39} # v7.3.0"
  case_ "$l 41 hex" "unpinned" "$s" $r ci.yaml "uses: $shared@${sha}0 # v7.3.0"
  case_ "$l upper-case sha" "unpinned" "$s" $r ci.yaml "uses: $shared@${sha^^} # v7.3.0"
  case_ "$l no ref" "unpinned" "$s" $r ci.yaml "uses: $shared"
  case_ "$l .yml file, branch" "unpinned" "$s" $r ci.yml "uses: $shared@main"
  case_ "$l sha, no comment" "no-version" "$s" $r ci.yaml "uses: $shared@$sha"
  case_ "$l sha, comment is not a version" "no-version" "$s" $r ci.yaml "uses: $shared@$sha # main"
  case_ "$l sha, comment is a partial version" "no-version" "$s" $r ci.yaml "uses: $shared@$sha # v7.3"
  # Not the shared auto-release: other workflows, and its look-alikes.
  case_ "$l another shared workflow on a branch" pass "$s" $r ci.yaml "uses: truvity/ci-workflows/.github/workflows/check.yaml@main"
  case_ "$l a look-alike file name" pass "$s" $r ci.yaml "uses: truvity/ci-workflows/.github/workflows/auto-release-self.yaml@main"
  case_ "$l a fork's auto-release is not the shared one" pass "$s" $r ci.yaml "uses: someone/ci-workflows/.github/workflows/auto-release.yaml@main"
  case_ "$l a commented-out bad call" pass "$s" $r ci.yaml "# uses: $shared@master"
  # R2: a path inside the caller's own repository.
  case_ "$l local auto-release" "local-call" "$s" $r ci.yaml "uses: ./.github/workflows/auto-release.yaml"
  case_ "$l local auto-release, .yml" "local-call" "$s" $r ci.yml "uses: ./.github/workflows/auto-release.yml"
  case_ "$l local copy under another name" "local-call" "$s" $r ci.yaml "uses: ./.github/workflows/auto-release-self.yaml"
  case_ "$l local, quoted" "local-call" "$s" $r ci.yaml "uses: './.github/workflows/auto-release.yaml'"
  case_ "$l local call to a workflow that is not a release" pass "$s" $r ci.yaml "uses: ./.github/workflows/candidate.yaml"
  case_ "$l a local action in a step" pass "$s" $r ci.yaml "- uses: ./tagged-pins"
  # The allowlist: one repository, one caller file.
  case_ "$l allowlisted self-caller" pass "$s" truvity/ci-actions auto-release.yaml "uses: ./.github/workflows/auto-release.yaml"
  case_ "$l allowlisted self-caller, repository in capitals" pass "$s" Truvity/CI-Actions auto-release.yaml "uses: ./.github/workflows/auto-release.yaml"
  case_ "$l allowlisted repository, another caller file" "local-call" "$s" truvity/ci-actions other.yaml "uses: ./.github/workflows/auto-release.yaml"
  case_ "$l allowlisted file name, another repository" "local-call" "$s" acme/ledger auto-release.yaml "uses: ./.github/workflows/auto-release.yaml"
  case_ "$l ci-workflows' own caller, local call (before 0120ed2)" "local-call" "$s" truvity/ci-workflows auto-release-self.yaml "uses: ./.github/workflows/auto-release.yaml"
  case_ "$l ci-workflows' own caller, by commit" pass "$s" truvity/ci-workflows auto-release-self.yaml "uses: $shared@$sha # v7.3.0"
}
all_cases "$body" ""

# A checkout with no workflows is not a failure, and a bad file among good
# ones is found.
d=$(checkout empty); rmdir "$d/.github/workflows"
if out=$(run_block "$d" acme/ledger "$body" 2>&1); then ok "no workflow directory: passes"; else bad "no workflow directory: refused"; fi
d=$(checkout mixed)
caller "$d" good.yaml "uses: $shared@$sha # v7.3.0"; caller "$d" bad.yaml "uses: $shared@main"
if out=$(run_block "$d" acme/ledger "$body" 2>&1); then bad "good and bad files: passed"
elif grep -q 'file=.github/workflows/bad.yaml,line=5::' <<<"$out" && ! grep -q 'file=.github/workflows/good.yaml' <<<"$out"; then ok "good and bad files: names the bad file and line"
else bad "good and bad files: did not name the bad file"; echo "$out" | sed 's/^/      /'; fi

# This repository's own callers pass.
if out=$(cd "$root" && env -i PATH="$PATH" REPOSITORY=truvity/ci-workflows bash "$body" 2>&1); then ok "this repository's own workflows: pass"
else bad "this repository's own workflows: refused"; echo "$out" | sed 's/^/      /'; fi

# Mutation proof: each rule, removed, must turn a case red.
for rule in sha version local; do
  grep -q "# rule:$rule\$" "$body" || { bad "the step has no '# rule:$rule' line"; continue; }
  sed "/# rule:$rule\$/d" "$body" >"$tmp/no-$rule.sh"
  before=$fail; fail=0
  quiet=$(all_cases "$tmp/no-$rule.sh" "no-$rule:" 2>&1) || true
  red=$(grep -c '^FAIL' <<<"$quiet" || true)
  fail=$before
  if [ "$red" -gt 0 ]; then ok "removing rule $rule turns $red case(s) red"
  else bad "removing rule $rule changed no case: the rule is not tested"; fi
done

[ "$fail" = 0 ] || { echo "release-bot cases: FAILED"; exit 1; }
echo "release-bot cases: all passed"
