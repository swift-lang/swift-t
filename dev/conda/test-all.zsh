#!/bin/zsh
set -eu

# TEST ALL
# Test all swift-t Anaconda packages with test-all.mk.
# All Python versions test in parallel; swift-t and swift-t-r for one
# version are tested one after the other.  Each package gets a fresh
# conda env.  Each package's summary goes to pkgs/PACKAGE.result.
#
# Usage:
#   test-all.zsh -p PLATFORM [-j N] [-b N] [TARGET ...]
#     -p PLATFORM  conda platform of the packages, e.g. osx-arm64 or
#                  linux-64 (required)
#     -j N     number of versions to test in parallel
#              (default: 5, or $PARALLELISM)
#     -b N     conda BUILD_NUMBER of the packages (default: 0)
#     TARGET   make target, e.g. pkgs-312.  Default: all
#
# Examples:
#   test-all.zsh -p osx-arm64                  # all versions, 5 at a time
#   test-all.zsh -p osx-arm64 -j 1 pkgs-311    # Python 3.11 only, both flavors

DEV_CONDA=${0:A:h}
TURBINE_TOP=${DEV_CONDA:h:h}/turbine
TOP=${DEV_CONDA:h:h:h}
PARALLELISM=${PARALLELISM:-5}

source $TURBINE_TOP/code/scripts/helpers.zsh

help()
{
  cat <<'END'
usage: test-all.zsh -p PLATFORM [-j N] [-b N] [TARGET ...]
       test-all.zsh -h

Test the swift-t Anaconda packages in pkgs/ for every Python version
marked in pythons.txt.  Each package gets a fresh conda env and runs
minimal Swift/T programs: hello, python() and (swift-t-r) R().
Results: pkgs/PACKAGE.result.

options:
  -p PLATFORM  conda platform of the packages, e.g. osx-arm64 or
            linux-64 (required)
  -j N      number of versions to test in parallel (default: 5,
            or $PARALLELISM)
  -b N      conda BUILD_NUMBER of the packages (default: 0, or
            $BUILD_NUMBER)
  -h        show this help and exit

targets:
  TARGET    make target, e.g. pkgs-312 (one Python version).
            Default: all

examples:
  test-all.zsh -p osx-arm64                  test everything
  test-all.zsh -p osx-arm64 -j 1 pkgs-311    Python 3.11 only, both flavors
END
  exit 0
}

zparseopts -D -E -F h=HELP j:=J b:=B p:=P
if (( ${#HELP} )) help
if (( ${#P} )) export PLATFORM=${P[2]}
if [[ ${PLATFORM:-} == "" ]] \
  abort "test-all.zsh: Provide -p PLATFORM (e.g. -p osx-arm64)"

if (( ${#J} )) PARALLELISM=${J[2]}
# test-1.zsh reads BUILD_NUMBER from the environment
if (( ${#B} )) {
  if [[ ${B[2]} != <-> ]] \
    abort "test-all.zsh: -b needs N >= 0, got ${B[2]}"
  export BUILD_NUMBER=${B[2]}
}

TARGETS=( ${@:-all} )

msg()
{
  print ${(%)DATE_FMT_S} "test-all.zsh:" ${*}
}

msg "PLATFORM:     $PLATFORM"
msg "PARALLELISM:  $PARALLELISM"
msg "BUILD_NUMBER: ${BUILD_NUMBER:-0}"
msg "TARGETS:      ${TARGETS[*]}"
msg "START         ${(%)DATE_FMT_S}"

T0=$SECONDS

cd $DEV_CONDA
set +e
make -f test-all.mk -j $PARALLELISM -k $TARGETS
RC=$?
set -e

T1=$SECONDS
printf -v DURATION "%i" $[ T1 - T0 ]
msg "STOP " ${(%)DATE_FMT_S} "make exit=$RC  elapsed=${DURATION}s"
print
msg "Results (pkgs/*.result):"
for R in $TOP/pkgs/*.result(N)
do
  print "  ${R:t}: $(grep '^# result' $R)"
done
if (( RC )) {
  msg "ERROR RC=$RC"
} else {
  msg "SUCCESS"
}
exit $RC
