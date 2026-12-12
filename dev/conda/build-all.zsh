#!/bin/zsh
set -eu

# BUILD ALL
# Build all swift-t Anaconda packages with build-all.mk.
# All Python versions build in parallel; swift-t and swift-t-r for
# one version are built one after the other.
# Timing for each build is in /tmp/$USER/claude/build-logs/timing.log.
#
# Usage:
#   build-all.zsh -p PLATFORM [-f] [-j N] [-b N] [TARGET ...]
#     -p PLATFORM  conda platform to build, e.g. linux-64 (required)
#     -f           force: rebuild packages that are already in pkgs/
#                  (old packages are kept as .conda.~N~)
#     -j N         number of parallel builds (default: 5, or $PARALLELISM)
#     -b N         conda BUILD_NUMBER (default: 0, or $BUILD_NUMBER)
#     TARGET       make target, e.g. pkgs-312.  Default: all
#
# Examples:
#   build-all.zsh -p linux-64                 # all, 5 at a time
#   build-all.zsh -p linux-64 -j 2 pkgs-313   # Python 3.13 only
#   build-all.zsh -p linux-64 -f pkgs-311     # rebuild Python 3.11
#   build-all.zsh timing                      # show the timing log

DEV_CONDA=${0:A:h}
TURBINE_TOP=${DEV_CONDA:h:h}/turbine
PARALLELISM=${PARALLELISM:-5}
LOGS=/tmp/$USER/claude/build-logs

source $TURBINE_TOP/code/scripts/helpers.zsh

help()
{
  cat <<'END'
usage: build-all.zsh -p PLATFORM [-f] [-j N] [-b N] [TARGET ...]
       build-all.zsh timing
       build-all.zsh -h

Build the swift-t Anaconda packages for PLATFORM for every Python
version marked "ready" in pythons.txt.  Run gen-build.zsh first to
create pythons.txt.  Each version runs build-1.zsh once, which builds
swift-t and swift-t-r.  Packages already in pkgs/ are skipped unless -f.

options:
  -p PLATFORM  conda platform to build, e.g. linux-64 (required)
  -f        force: rebuild packages that are already in pkgs/
            (old packages are kept as .conda.~N~, old .time files
            as .time.~N~)
  -j N      number of versions to build in parallel (default: 5,
            or $PARALLELISM)
  -b N      conda BUILD_NUMBER for the packages (default: 0, or
            $BUILD_NUMBER).  Package names end in _N.conda.
  -h        show this help and exit

targets:
  TARGET    make target, e.g. pkgs-312 (one Python version).
            Default: all

commands:
  timing    show the timing log (/tmp/woz/claude/build-logs/timing.log)

examples:
  build-all.zsh -p linux-64                build everything still missing
  build-all.zsh -p linux-64 -j 2 pkgs-313  Python 3.13 only, both flavors
  build-all.zsh -p linux-64 -f pkgs-311    rebuild Python 3.11, both flavors
  build-all.zsh timing                     show the timing log
END
  exit 0
}

zparseopts -D -E -F h=HELP j:=J f=F p:=P b:=B
if (( ${#HELP} )) help
if (( ${#J} )) PARALLELISM=${J[2]}
# build-1.zsh reads BUILD_NUMBER from the environment
if (( ${#B} )) {
  if [[ ${B[2]} != <-> ]] abort "build-all.zsh: -b needs N >= 0, got ${B[2]}"
  export BUILD_NUMBER=${B[2]}
}
# build-1.zsh reads FORCE from the environment
if (( ${#F} )) export FORCE=1
# build-1.zsh and the make rules read PLATFORM from the environment
if (( ${#P} )) {
  export PLATFORM=${P[2]}
} else {
  abort "build-all.zsh: Provide -p PLATFORM (e.g. -p linux-64)"
}

TARGETS=( ${@:-all} )

mkdir -p $LOGS

if [[ ${TARGETS} == timing ]] {
  cat $LOGS/timing.log 2>/dev/null || print "no timing log yet"
  exit
}

msg()
{
  print ${(%)DATE_FMT_S} "build-all.zsh:" ${*}
}

msg "PLATFORM:    $PLATFORM"
msg "PARALLELISM: $PARALLELISM"
msg "TARGETS:     ${TARGETS[*]}"

msg "START" ${(%)DATE_FMT_S}
T0=$SECONDS

PS4='+ '

cd $DEV_CONDA
set +e
(
  set -x
  make -f build-all.mk -j $PARALLELISM -k $TARGETS
)
RC=$?
set -e

T1=$SECONDS
printf -v DURATION "%i" $[ T1 - T0 ]
msg "STOP " ${(%)DATE_FMT_S}  "make exit=$RC  elapsed=${DURATION}s"
print
msg "Timing (from $LOGS/timing.log):"
cat $LOGS/timing.log 2>/dev/null || print "  (none)"
if (( RC )) {
  msg "ERROR RC=$RC"
} else {
  msg "SUCCESS"
}
exit $RC
