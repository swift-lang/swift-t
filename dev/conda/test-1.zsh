#!/bin/zsh
set -eu

# TEST-1
# Test the swift-t packages for one Python version.  For each flavor,
# make a fresh conda env from the package in pkgs/ and run minimal
# Swift/T programs:
#   hello   printf works
#   python  python() returns a value
#   R       R() returns a value (swift-t-r only)
# The summary goes to pkgs/PACKAGE.result, with the test outputs.
#
# Usage: test-1.zsh VERSION [FLAVOR ...]
#   VERSION  Python version without the dot, e.g. 312
#   FLAVOR   swift-t, swift-t-r.  Default: both
#
# Environment:
#   PLATFORM      conda platform of the packages, e.g. osx-arm64 or
#                 linux-64 (required; test-all.zsh -p sets it)
#   BUILD_NUMBER  package build number (default 0)
#
# Test envs and logs stay under /tmp/$USER/claude/test/PACKAGE/.
# Each run makes a new env: the old one is removed first.

DEV_CONDA=${0:A:h}
TURBINE_TOP=${DEV_CONDA:h:h}/turbine
TOP=${DEV_CONDA:h:h:h}
PKGS=$TOP/pkgs
MINI=/tmp/$USER/claude/Miniconda
TESTS=/tmp/$USER/claude/test
BUILD_NUMBER=${BUILD_NUMBER:-0}

source $TURBINE_TOP/code/scripts/helpers.zsh

# Like build-1.zsh: the platform comes from the environment
if [[ ${PLATFORM:-} == "" ]] \
  abort "test-1: PLATFORM not set; use test-all.zsh -p PLATFORM"

SWIFT_VERSION=$(grep '^SWIFT_T_VERSION=' \
                $TOP/311/dev/get-versions.sh | cut -d= -f2)

msg()
{
  print ${(%)DATE_FMT_S} "test-1: ${*}"
}

if (( ${#*} < 1 )) abort "usage: test-1.zsh VERSION [FLAVOR ...]"
V=$1
shift
if (( ${#*} == 0 )) {
  FLAVORS=( swift-t swift-t-r )
} else {
  FLAVORS=( "$@" )
}

# The base conda for this Python version
CONDA=$MINI/$V-B/bin/conda
if [[ ! -x $CONDA ]] abort "no conda for Python $V at $CONDA"

# Test one flavor; return 0 for PASS, 1 for FAIL
test_flavor()
{
  local FLAVOR=$1
  # osx-arm64 names have no hash (py311_0);
  # linux-64  names do (py311h3fd9d12_0)
  local TOKEN=$FLAVOR-$SWIFT_VERSION-py${V} FILES

  if [[ $PLATFORM == osx-arm64 ]] {
    FILES=( $PKGS/${TOKEN}_${BUILD_NUMBER}.conda(N) )
  } else {
    FILES=( $PKGS/${TOKEN}*h*_${BUILD_NUMBER}.conda(N) )
  }
  if (( ${#FILES} != 1 )) {
    msg "$FLAVOR: expected one package in pkgs/, found ${#FILES}"
    return 1
  }
  local PKG=$FILES[1]
  local NAME=${PKG:t:r}
  local SPEC_BUILD=${NAME##*-}
  local T=$TESTS/$NAME
  local ENV=$T/env
  local LOG=$T/setup.log
  local RESULT=$PKGS/$NAME.result
  local STATUS=PASS
  local OK=1
  local RESULTS=()

  msg "$NAME: fresh test env in $ENV"
  rm -rf $T
  mkdir -p $T/channel/$PLATFORM $T/tests $T/work
  cp $PKG $T/channel/$PLATFORM/
  $CONDA index $T/channel > $LOG 2>&1 || OK=0
  if (( OK )) {
    # osx-arm64 swift-t-r needs emews-r, which is only in the swift-t channel
    # (same as conda-build.sh)
    local EXTRA=()
    if [[ $FLAVOR == swift-t-r && $PLATFORM == osx-arm64 ]] {
      EXTRA=( -c swift-t )
    }
    $CONDA create -y -q -p $ENV --override-channels \
      -c file://$T/channel -c conda-forge $EXTRA \
      "$FLAVOR=$SWIFT_VERSION=$SPEC_BUILD" >> $LOG 2>&1 || OK=0
  }
  if (( ! OK )) {
    msg "$NAME: env setup failed, see $LOG"
    return 1
  }

  # The test programs live in dev/conda/tests
  cp $DEV_CONDA/tests/test-*.swift $T/tests/

  # run_test NAME FILE EXPECTED-TEXT
  run_test()
  {
    local TEST=$1 FILE=$2 EXPECT=$3
    local OUT=$T/$TEST.out
    local RC=1
    if (( OK )) {
      ( cd $T/work && \
        PATH=$ENV/bin:$PATH CONDA_PREFIX=$ENV \
        $ENV/bin/swift-t -l -n 2 -r $T/tests $T/tests/$FILE ) \
        > $OUT 2>&1 && RC=0 || RC=1
    }
    if (( RC == 0 )) && grep -q -F -- "$EXPECT" $OUT
    then
      RESULTS+=( "$TEST PASS" )
      msg "$NAME: $TEST PASS"
    else
      RESULTS+=( "$TEST FAIL" )
      STATUS=FAIL
      msg "$NAME: $TEST FAIL, see $OUT"
    fi
  }

  if (( ! OK )) STATUS=FAIL
  run_test hello test-hello.swift "hello from swift-t"
  run_test python test-py.swift "python: 4"
  if [[ $FLAVOR == swift-t-r ]] \
    run_test R test-r.swift "R: 4"

  {
    print "# $NAME"
    print "# DATE:   $(date '+%Y-%m-%d %H:%M:%S')"
    print "# ENV:    $ENV"
    print "# RESULT: $STATUS"
    print -l $RESULTS
    print
    print "== setup log (tail)"
    tail -n 40 $LOG 2>/dev/null
    for F in $T/*.out(N)
    do
      print
      print "== ${F:t}"
      cat $F
    done
  } > $RESULT
  msg "$NAME: result $STATUS in $RESULT"

  [[ $STATUS == PASS ]]
}

EXIT_CODE=0
for FLAVOR in $FLAVORS
do
  if ! test_flavor $FLAVOR
  then
    EXIT_CODE=1
  fi
done

if (( EXIT_CODE )) {
  msg "ERROR EXIT_CODE=$EXIT_CODE"
} else {
  msg "SUCCESS"
}
exit $EXIT_CODE
