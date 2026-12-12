#!/bin/zsh
set -eu

# TEST ALL
# Test all swift-t Anaconda packages with test-all.mk.
# All Python versions test in parallel; swift-t and swift-t-r for one
# version are tested one after the other.  Each package gets a fresh
# conda env.  Each package's summary goes to pkgs/PACKAGE.result.
#
# Usage:
#   test-all.zsh [-j N] [-b N] [TARGET ...]
#     -j N     number of versions to test in parallel
#              (default: 5, or $PARALLELISM)
#     -b N     conda BUILD_NUMBER of the packages (default: 0)
#     TARGET   make target, e.g. pkgs-312.  Default: all
#
# Examples:
#   test-all.zsh                   # all versions, 5 at a time
#   test-all.zsh -j 1 pkgs-311     # Python 3.11 only, both flavors

DEV_CONDA=${0:A:h}
TOP=${DEV_CONDA:h:h:h}
PARALLELISM=${PARALLELISM:-5}

help()
{
  cat <<'END'
usage: test-all.zsh [-j N] [-b N] [TARGET ...]
       test-all.zsh -h

Test the swift-t Anaconda packages in pkgs/ for every Python version
marked in pythons.txt.  Each package gets a fresh conda env and runs
minimal Swift/T programs: hello, python() and (swift-t-r) R().
Results: pkgs/PACKAGE.result.

options:
  -j N      number of versions to test in parallel (default: 5,
            or $PARALLELISM)
  -b N      conda BUILD_NUMBER of the packages (default: 0, or
            $BUILD_NUMBER)
  -h        show this help and exit

targets:
  TARGET    make target, e.g. pkgs-312 (one Python version).
            Default: all

examples:
  test-all.zsh                   test everything
  test-all.zsh -j 1 pkgs-311     Python 3.11 only, both flavors
END
  exit 0
}

zparseopts -D -E -F h=HELP j:=J b:=B
if (( ${#HELP} )) help
if (( ${#J} )) PARALLELISM=${J[2]}
# test-1.zsh reads BUILD_NUMBER from the environment
if (( ${#B} )) {
  if [[ ${B[2]} != <-> ]] {
    print "test-all.zsh: -b needs N >= 0, got ${B[2]}"
    exit 1
  }
  export BUILD_NUMBER=${B[2]}
}

TARGETS=( ${@:-all} )

msg()
{
  print "test-all.zsh:" ${*}
}

msg "PARALLELISM: $PARALLELISM"
msg "BUILD_NUMBER: ${BUILD_NUMBER:-0}"
msg "TARGETS: ${TARGETS[*]}"
msg "START" $(date '+%Y-%m-%d %H:%M:%S')
T0=$SECONDS

cd $DEV_CONDA
set +e
make -f test-all.mk -j $PARALLELISM -k $TARGETS
RC=$?
set -e

msg "STOP " $(date '+%Y-%m-%d %H:%M:%S') "make exit=$RC  elapsed=$[ SECONDS - T0 ]s"
print
msg "Results (pkgs/*.result):"
for R in $TOP/pkgs/*.result(N)
do
  print "  ${R:t}: $(grep '^# result' $R)"
done
exit $RC
