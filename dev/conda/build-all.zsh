#!/bin/zsh
set -eu

# BUILD ALL
# Build all swift-t Anaconda packages (osx-arm64) with build-all.mk.
# All Python versions build in parallel; swift-t and swift-t-r for
# one version are built one after the other.
# Timing for each build is in /tmp/woz/claude/build-logs/timing.log.
#
# Usage:
#   build-all.zsh [-f] [-j N] [TARGET ...]
#     -f        force: rebuild packages that are already in pkgs/
#               (old packages are kept as .conda.~N~)
#     -j N      number of parallel builds (default: 5, or $JOBS)
#     TARGET    make target, e.g. pkgs-312.  Default: all
#
# Examples:
#   build-all.zsh                 # all packages, 5 at a time
#   build-all.zsh -j 2 pkgs-313   # Python 3.13 only, both flavors
#   build-all.zsh -f pkgs-311     # rebuild Python 3.11, both flavors
#   build-all.zsh timing          # show the timing log

DEV_CONDA=${0:A:h}

JOBS=${JOBS:-5}
zparseopts -D -E -F j:=J f=FORCE_OPT
if (( ${#J} )) JOBS=${J[2]}
# build-1.zsh reads FORCE from the environment (make passes it on)
if (( ${#FORCE_OPT} )) export FORCE=1

TARGETS=( ${@:-all} )
LOGS=/tmp/woz/claude/build-logs

mkdir -p $LOGS

if [[ ${TARGETS} == timing ]] {
  cat $LOGS/timing.log 2>/dev/null || print "no timing log yet"
  exit 0
}

print "build-all.zsh: jobs=$JOBS targets=${TARGETS[*]}"
print "build-all.zsh: START $(date '+%F %T')"
T0=$(date +%s)

cd $DEV_CONDA
set +e
make -f build-all.mk -j$JOBS -k $TARGETS
RC=$?
set -e

T1=$(date +%s)
print "build-all.zsh: STOP  $(date '+%F %T')  make rc=$RC  elapsed=$((T1-T0))s"
print
print "Timing (from $LOGS/timing.log):"
cat $LOGS/timing.log 2>/dev/null || print "  (none)"
exit $RC
