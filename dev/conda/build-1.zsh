#!/bin/zsh
set -eu

# BUILD-1
# Build swift-t and swift-t-r for one Python version, then copy the
# packages into pkgs/.  The Python version must be "ready" in pythons.txt
# (written by gen-build.zsh).  A package that is already in pkgs/ is skipped.
#
# Usage: build-1.zsh VERSION
#   VERSION  Python version without the dot, e.g. 312
#
# Environment:
#   BUILD_NUMBER  conda build number (default 0)
#   R_VERSION     R version passed to conda-build.sh -r (default 4.4;
#                 unused on osx-arm64)
#   FORCE         1: rebuild even if the package is already in pkgs/.
#                 The old pkgs/ file is kept as .conda.~N~ and the old
#                 conda-bld output is moved aside first.  (build-all.zsh -f)
#
# Timing is appended to LOGS/timing.log.  Each build's output goes to
# LOGS/pyVERSION-FLAVOR.out.

DEV_CONDA=${0:A:h}
TOP=${DEV_CONDA:h:h:h}
PKGS=$TOP/pkgs
LOGS=/tmp/woz/claude/build-logs
TIMING=$LOGS/timing.log
PLATFORM=osx-arm64
BUILD_NUMBER=${BUILD_NUMBER:-0}
R_VERSION=${R_VERSION:-4.4}
FORCE=${FORCE:-0}

V=${1:?usage: build-1.zsh VERSION}

SWIFT_VERSION=$(grep '^SWIFT_T_VERSION=' $TOP/311/dev/get-versions.sh | cut -d= -f2)

# Find this version line in pythons.txt
LINE=$(grep "^$V " $TOP/pythons.txt 2>/dev/null || true)
if (( ${#LINE} == 0 )) {
  print "build-1: no Python $V in pythons.txt; run gen-build.zsh" >&2
  exit 1
}
F=( ${(s: :)LINE} )
# Fields: 1 VERSION  2 PYTHON_VERSION  3 BIN  4 PREFIX  5 CLONE  6 STATUS...
PYVER=$F[2]
BIN=$F[3]
PREFIX=$F[4]
CLONE=$F[5]
STATUS=${(j: :)F[6,-1]}
if [[ $STATUS != ready ]] {
  print "build-1: py$V is not ready: $STATUS" >&2
  exit 1
}

mkdir -p $LOGS $PKGS
export PATH=$BIN:$PATH

print "build-1: py$V  python $PYVER  swift-t $SWIFT_VERSION"

for FLAVOR in swift-t swift-t-r
do
  PKG=$PKGS/$FLAVOR-$SWIFT_VERSION-py${V}_${BUILD_NUMBER}.conda
  if [[ -f $PKG && $FORCE != 1 ]] {
    print "build-1: $FLAVOR: already in pkgs/, skipped (use -f to rebuild)"
    continue
  }

  if [[ $FLAVOR == swift-t-r ]] {
    RARGS=( -r $R_VERSION )
  } else {
    RARGS=()
  }
  LOG=$LOGS/py$V-$FLAVOR.out

  # conda-build.sh refuses a BUILD_NUMBER that already exists in conda-bld,
  # so a forced rebuild moves the old output aside first
  OLD_BUILT=$PREFIX/conda-bld/$PLATFORM/$FLAVOR-$SWIFT_VERSION-py${V}_${BUILD_NUMBER}.conda
  if [[ $FORCE == 1 && -f $OLD_BUILT ]] {
    mv $OLD_BUILT $OLD_BUILT.$(date +%s).replaced
    print "build-1: $FLAVOR: old conda-bld output moved aside"
  }

  print "build-1: $FLAVOR: building; log $LOG"
  START=$(date '+%F %T')
  print "$START START py$V $FLAVOR $SWIFT_VERSION" >> $TIMING
  T0=$(date +%s)

  set +e
  ( cd $CLONE/dev/conda && zsh ./conda-build.sh $RARGS $PLATFORM $BUILD_NUMBER ) > $LOG 2>&1
  RC=$?
  set -e

  T1=$(date +%s)
  END=$(date '+%F %T')
  ELAPSED=$((T1-T0))
  MMSS=$(printf '%02d:%02d' $((ELAPSED/60)) $((ELAPSED%60)))
  print "$END END   py$V $FLAVOR $SWIFT_VERSION exit=$RC time=$MMSS" >> $TIMING

  if (( RC != 0 )) {
    print "build-1: $FLAVOR: FAILED (rc=$RC); see $LOG" >&2
    exit $RC
  }

  BUILT=$PREFIX/conda-bld/$PLATFORM/$FLAVOR-$SWIFT_VERSION-py${V}_${BUILD_NUMBER}.conda
  if [[ ! -f $BUILT ]] {
    print "build-1: $FLAVOR: build reported success but $BUILT is missing" >&2
    exit 1
  }
  # An older pkgs/ file is kept as .conda.~N~ by mv --backup=numbered
  cp $BUILT $PKG.new
  mv --backup=numbered $PKG.new $PKG
  print "build-1: $FLAVOR: copied to $PKG"

  # Timing for this package, next to it in pkgs/
  # An older .time file is kept as .time.~N~ by mv --backup=numbered
  TIME_FILE=${PKG%.conda}.time
  print "package: ${PKG:t}
python:  $PYVER
start:   $START
end:     $END
seconds: $((T1-T0))
rc:      $RC" > $TIME_FILE.new
  mv --backup=numbered $TIME_FILE.new $TIME_FILE
  print "build-1: $FLAVOR: timing in $TIME_FILE"
done

print "build-1: py$V done"
