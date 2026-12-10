#!/bin/zsh
set -eu

# GH TEST POLL ZSH
# Watch the GitHub Actions runs for a commit, reporting each job as
# it finishes.  Exits when every run is done: 0 if all succeeded,
# else 1.  Run from inside the repository; needs gh, logged in.

# Usage: gh-test-poll.zsh [COMMIT] [INTERVAL]
#   COMMIT:   any form git rev-parse accepts; default HEAD
#   INTERVAL: seconds between polls; default 60

COMMIT=${1:-HEAD}
INTERVAL=${2:-60}

msg()
{
  print "gh-test-poll:" ${*}
}

# gh run list --commit matches only the full SHA
SHA=$( git rev-parse $COMMIT )
msg "commit ${SHA[1,9]}, every ${INTERVAL}s"

# Fields are separated by "|": KIND|STATE|CONCLUSION|RUN|JOB|ID
JQ='.name as $n
    | ("RUN|\(.status)|\(.conclusion)|\($n)|-|run"),
      (.jobs[] |
       "JOB|\(.status)|\(.conclusion)|\($n)|\(.name)|\(.databaseId)")'

# Keys of jobs and runs already reported
typeset -A SEEN
FAILURES=0

while true
do
  # Relist each time: runs appear a few seconds after a push,
  # and not all at once
  RUNS=( $( gh run list --commit $SHA --json databaseId \
              --jq '.[].databaseId' 2> /dev/null ) ) || RUNS=()
  FINISHED=0
  for R in $RUNS
  do
    # Tolerate transient gh or network failures: retry next poll
    # Not LINES: in zsh that is the terminal height, an integer, so
    # assigning text to it evaluates the text as arithmetic
    JOB_LINES=$( gh run view $R --json status,conclusion,name,jobs \
                   --jq $JQ 2> /dev/null ) || continue
    for LINE in ${(f)JOB_LINES}
    do
      IFS='|' read -r KIND STATE CONCLUSION WORKFLOW JOB ID <<< $LINE
      if [[ $STATE != completed ]] continue
      if [[ $KIND == RUN ]] FINISHED=$(( FINISHED + 1 ))
      KEY="$R-$ID"
      if (( ${+SEEN[$KEY]} )) continue
      SEEN[$KEY]=1
      if [[ $KIND == RUN ]]
      then
        msg "$WORKFLOW: OVERALL $CONCLUSION"
        if [[ $CONCLUSION != success ]] FAILURES=$(( FAILURES + 1 ))
      else
        msg "$WORKFLOW / $JOB: $CONCLUSION"
      fi
    done
  done

  if (( ${#RUNS} > 0 && FINISHED == ${#RUNS} )) break
  sleep $INTERVAL
done

msg "runs: ${#RUNS}"
if (( FAILURES > 0 )) {
  msg "failures: ${FAILURES}"
  exit 1
}
msg "SUCCESS"
