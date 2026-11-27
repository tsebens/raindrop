#!/usr/bin/env bash
# Creates (or updates) the pipeline's fixed label set (docs/process.md, "Labels that drive automation")
# in a repository. Idempotent. Usage: tools/create-labels.sh owner/repo
set -euo pipefail
repo="${1:?usage: create-labels.sh owner/repo}"

label() { # name colour description
  gh label create "$1" -R "$repo" --color "$2" --description "$3" --force >/dev/null
  echo "  $1"
}

echo "Labels in $repo:"
label design            c5def5 "Still being thought through, or a pipeline proposal. Inert"
label concept           1d76db "Ready for breakdown (starts organization)"
label plan-proposed     fbca04 "Breakdown awaits plan review (starts plan review)"
label plan-rejected     e99695 "Breakdown sent back (starts organization)"
label plan-approved     0e8a16 "Arcs created"
label arc               5319e7 "A unit of work"
label blocked           b60205 "Waits on its Blocked by: issues"
label ready             0e8a16 "Queued for the dispatcher"
label claimed           d93f0b "A development build has it"
label in-review         fbca04 "Has an open PR"
label ci-green          0e8a16 "CI passed on the current head (starts review)"
label changes-requested d93f0b "Rework needed (starts rework on arc PRs)"
label rework:1          f9d0c4 "One review round so far"
label rework:2          f9d0c4 "Two review rounds so far"
label rework:3          f9d0c4 "Three review rounds; the next failure escalates"
label approved          0e8a16 "Review passed"
label decision          bfdadc "A recorded design decision"
label needs-human       b60205 "Pipeline stopped here; the owner decides"
