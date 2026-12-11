#!/usr/bin/env bash
# slym-issue-coder.sh — turn an issue into a script, a trace, and a comment.
#
# env:
#   ISSUE        the issue number
#   BUNDLE       the bundle directory (a repo path)
#   OUT          the file the bundle writes (default: script.sh)
#   GH_TOKEN     token for gh
#   SLYM_*       endpoint/model/api-key for slym
set -euo pipefail

: "${ISSUE:?set ISSUE to the issue number}"
: "${BUNDLE:?set BUNDLE to the bundle directory}"
OUT="${OUT:-script.sh}"

# 1. the bundle must exist (fail loud, not silent)
[[ -f "$BUNDLE/SKILL.md" ]] || {
  echo "error: bundle not found: $BUNDLE" >&2
  echo "       a bundle is a directory with a SKILL.md." >&2
  exit 1
}

# 2. the issue is the task
gh issue view "$ISSUE" --json title,body \
  -q '"\(.title)\n\n\(.body)"' > issue.txt

# 3. run the bundle; the trace is kept, the last message is the comment
cat issue.txt \
  | slym "$BUNDLE" --run "$(cat issue.txt)" \
  | tee trace.jsonl \
  | slym-show --last > comment.md

# 4. the contract: the bundle wrote $OUT (its write_file tool)
[[ -f "$OUT" ]] || {
  echo "error: the bundle did not write $OUT" >&2
  echo "       check the bundle's SKILL.md and its write_file tool." >&2
  exit 1
}

# 5. report
echo "wrote $OUT ($(wc -c < "$OUT") bytes)"
echo "comment: $(wc -c < comment.md) bytes"
echo "trace:   $(wc -l < trace.jsonl) lines"
