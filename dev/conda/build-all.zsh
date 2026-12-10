#!/bin/zsh
set -eu

# BUILD ALL
# Build all swift-t Anaconda packages with build-all.mk.
# All Python versions build in parallel; swift-t and swift-t-r for
# one version are built one after the other.
# Timing for each build is in /tmp/$USER/claude/build-logs/timing.log.
#
# Usage:
#   build-all.zsh [-f] [-j N] [TARGET ...]
#     -f        force: rebuild packages that are already in pkgs/
#               (old packages are kept as .conda.~N~)
#     -j N      number of parallel builds (default: 5, or $PARALLELISM)
#     TARGET    make target, e.g. pkgs-312.  Default: all
#
# Examples:
#   build-all.zsh                 # all packages, 5 at a time
#   build-all.zsh -j 2 pkgs-313   # Python 3.13 only, both flavors
#   build-all.zsh -f pkgs-311     # rebuild Python 3.11, both flavors
#   build-all.zsh timing          # show the timing log

DEV_CONDA=${0:A:h}
TURBINE_TOP=${DEV_CONDA:h:h}
source $TURBINE_TOP/code/scripts/helpers.zsh

PARALLELISM=${PARALLELISM:-5}
zparseopts -D -E -F h=HELP j:=J f=FORCE_OPT

if (( ${#HELP} )) {
  cat <<'END'
usage: build-all.zsh [-f] [-j N] [TARGET ...]
       build-all.zsh timing
       build-all.zsh -h

Build the swift-t Anaconda packages (osx-arm64) for every Python
version marked "ready" in pythons.txt.  Run gen-build.zsh first to
create pythons.txt.  Each version runs build-1.zsh once, which builds
swift-t and swift-t-r.  Packages already in pkgs/ are skipped unless -f.

options:
  -f        force: rebuild packages that are already in pkgs/
            (old packages are kept as .conda.~N~, old .time files
            as .time.~N~)
  -j N      number of versions to build in parallel (default: 5,
            or $PARALLELISM)
  -h        show this help and exit

targets:
  TARGET    make target, e.g. pkgs-312 (one Python version).
            Default: all

commands:
  timing    show the timing log (/tmp/woz/claude/build-logs/timing.log)

examples:
  build-all.zsh                  build everything still missing
  build-all.zsh -j 2 pkgs-313    Python 3.13 only, both flavors
  build-all.zsh -f pkgs-311      rebuild Python 3.11, both flavors
  build-all.zsh timing           show the timing log
END
  exit 0
}

if (( ${#J} )) PARALLELISM=${J[2]}
# build-1.zsh reads FORCE from the environment
if (( ${#FORCE_OPT} )) export FORCE=1

TARGETS=( ${@:-all} )
LOGS=/tmp/$USER/claude/build-logs

mkdir -p $LOGS

if [[ ${TARGETS} == timing ]] {
  cat $LOGS/timing.log 2>/dev/null || print "no timing log yet"
  exit
}

msg()
{
  print "build-all.zsh:" ${*}
}

msg "PARALLELISM: $PARALLELISM"
msg "TARGETS: ${TARGETS[*]}"

msg "START" ${(%)DATE_FMT_S}
T0=$SECONDS

cd $DEV_CONDA
set +e
make -f build-all.mk -j $PARALLELISM -k $TARGETS
RC=$?
set -e

T1=$SECONDS
msg "STOP " ${(%)DATE_FMT_S}  "make exit=$RC  elapsed=$[ T1 - T0 ]s"
print
msg "Timing (from $LOGS/timing.log):"
cat $LOGS/timing.log 2>/dev/null || print "  (none)"
exit $RC
