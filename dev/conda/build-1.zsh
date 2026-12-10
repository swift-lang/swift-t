#!/bin/zsh
set -eu

# BUILD-1
# Build swift-t and swift-t-r for one Python version, then copy the
# packages into pkgs/.  If this version's Python is not installed yet,
# install it first (see install_python below).  A package that is already
# in pkgs/ is skipped.
#
# Usage: build-1.zsh VERSION
#   VERSION  Python version without the dot, e.g. 312
#
# Environment:
#   PLATFORM      conda platform to build, e.g. linux-64 (required;
#                 build-all.zsh -p sets it)
#   BUILD_NUMBER  conda build number (default 0)
#   R_VERSION     R version passed to conda-build.sh -r (default 4.4)
#   FORCE         1: rebuild even if the package is already in pkgs/.
#                 The old pkgs/ file is kept as .conda.~N~ and the old
#                 conda-bld output is moved aside first.  (build-all.zsh -f)
#
# Timing is appended to LOGS/timing.log.  Each build's output goes to
# LOGS/pyVERSION-FLAVOR.out.  Install output goes to LOGS/install-pyVERSION.out.

DEV_CONDA=${0:A:h}
TOP=${DEV_CONDA:h:h:h}
PKGS=$TOP/pkgs
LOGS=/tmp/woz/claude/build-logs
TIMING=$LOGS/timing.log
BUILD_NUMBER=${BUILD_NUMBER:-0}
R_VERSION=${R_VERSION:-4.4}
FORCE=${FORCE:-0}

if (( ${#*} != 1 )) {
  print "usage: build-1.zsh VERSION"
  return 1
}
V=$1

source $TOP/$V/turbine/code/scripts/helpers.zsh

if [[ ${PLATFORM:-} == "" ]] \
  abort "build-1: PLATFORM not set; use build-all.zsh -p PLATFORM"

msg()
{
  print "build-1:" ${*}
}

timing()
{
  print ${*} >> $TIMING
}

SWIFT_VERSION=$(grep '^SWIFT_T_VERSION=' $TOP/311/dev/get-versions.sh | cut -d= -f2)

# Find this version line in pythons.txt
LINE=$(grep "^$V " $TOP/pythons.txt 2>/dev/null || true)
if (( ${#LINE} == 0 )) \
  abort "build-1: no Python $V in pythons.txt; run gen-build.zsh"

F=( ${(s: :)LINE} )
# Fields: 1 VERSION  2 PYTHON_VERSION  3 BIN  4 PREFIX  5 CLONE  6 STATUS...
BIN=$F[3]
PREFIX=$F[4]
CLONE=$F[5]

mkdir -p $LOGS $PKGS
INSTALL_LOG=$LOGS/install-py$V.out

# Fail with a message if a command fails (used by install_python)
do-step()
{
  if "$@" >> $INSTALL_LOG 2>&1
  then
    : OK
  else
    msg   "failed: see $INSTALL_LOG"
    abort "build-1: step:   $* "
  fi
}

# Install this version's Python if it is missing.
#   311-314: Miniconda NNN-B from minicondas/Miniconda-NNN_*.sh
#   315:     envs/py315 inside the 315-B installation, which is made from
#            the 3.14 installer and then used to create python=3.15
install-python()
{
  local BASE=$PREFIX
  local INST_V=$V
  if [[ $V == 315 ]] {
    BASE=${PREFIX:h:h}
    INST_V=314
  }

  if [[ ! -x $BASE/bin/python ]] {
    local INST=( $TOP/minicondas/Miniconda-${INST_V}_*.sh(N) )
    if (( ${#INST} == 0 )) {
      abort "build-1: "
            "no Miniconda-${INST_V} installer in $TOP/minicondas"
      exit 1
    }
    msg "py$V: installing ${INST[1]:t} into $BASE"
    do-step bash ${INST[1]} -b -p $BASE
  }

  if [[ $V == 315 && ! -x $PREFIX/bin/python ]] {
    msg "py$V: creating $PREFIX with python=3.15"
    do-step $BASE/bin/conda create -y -p $PREFIX -c conda-forge \
            "python=3.15"
  }

  if [[ ! -x $PREFIX/bin/conda-build || ! -x $PREFIX/bin/anaconda ]] {
    msg "py$V: installing conda-build and anaconda-client"
    local CHANNEL=()
    if [[ $V == 315 ]] CHANNEL=( -c conda-forge )
    do-step $BASE/bin/conda install -y -p $PREFIX $CHANNEL \
            conda-build anaconda-client
  }
}

msg "py$V  swift-t $SWIFT_VERSION"

if [[ ! -x $BIN/conda-build || ! -x $BIN/python ]] \
  install-python

PYVER=$($BIN/python --version 2>&1 | cut -d' ' -f2)
if [[ ! -x $BIN/conda-build || ! -x $BIN/anaconda ]] \
  abort "build-1: py$V: " \
        "conda-build or anaconda client still missing after install"

export PATH=$BIN:$PATH

write-stats()
# All variables dynamic
{
  print "package: ${PKG:t}"
  print "python:  $PYVER"
  print "start:   $START"
  print "end:     $END"
  print "seconds: $ELAPSED"
  print "exit:    $RC"
}

for FLAVOR in swift-t swift-t-r
do
  # conda-build puts a hash in the Python tag (py311h3fd9d12_0), so
  # match py311*_BUILD_NUMBER rather than an exact name
  EXISTING=( $PKGS/$FLAVOR-$SWIFT_VERSION-py${V}*_${BUILD_NUMBER}.conda(N) )
  if (( ${#EXISTING} )) && [[ $FORCE != 1 ]] {
    msg "$FLAVOR: already in pkgs/, skipped (use -f to rebuild)"
    continue
  }

  if [[ $FLAVOR == swift-t-r ]] {
    R_ARGS=( -r $R_VERSION )
  } else {
    R_ARGS=()
  }
  LOG=$LOGS/py$V-$FLAVOR.out

  # conda-build.sh refuses a BUILD_NUMBER that already exists in conda-bld,
  # so a forced rebuild moves the old output aside first
  OLD_BUILT=( $PREFIX/conda-bld/$PLATFORM/$FLAVOR-$SWIFT_VERSION-py${V}*_${BUILD_NUMBER}.conda(N) )
  if [[ $FORCE == 1 ]] {
    for OLD in $OLD_BUILT
    do
      msg "$FLAVOR: archiving:" ${OLD:t}
      mv $OLD $OLD.$(date +%s).replaced
    done
  }

  msg "LOG: $LOG"
  msg "$FLAVOR: building..."
  START=${(%)DATE_FMT_S}
  timing "$START START py$V $FLAVOR $SWIFT_VERSION"
  T0=$SECONDS

  set +e
  (
    set -eux
    cd $CLONE/dev/conda
    ./conda-build.sh $R_ARGS $PLATFORM $BUILD_NUMBER
  ) >& $LOG
  RC=$?
  set -e

  T1=$SECONDS
  END=${(%)DATE_FMT_S}
  ELAPSED=$[ T1 - T0 ]
  printf -v MMSS '%02d:%02d' $[ ELAPSED / 60 ] $[ ELAPSED % 60 ]
  timing "$END END   py$V $FLAVOR $SWIFT_VERSION exit=$RC time=$MMSS"

  if (( RC != 0 )) \
    abort "build-1: $FLAVOR: FAILED (rc=$RC); see $LOG"

  BUILT_LIST=( $PREFIX/conda-bld/$PLATFORM/$FLAVOR-$SWIFT_VERSION-py${V}*_${BUILD_NUMBER}.conda(N) )
  if (( ${#BUILT_LIST} != 1 )) \
    abort "build-1: $FLAVOR: expected one built package, found ${#BUILT_LIST}"
  BUILT=$BUILT_LIST[1]
  PKG=$PKGS/${BUILT:t}

  # An older pkgs/ file is kept as .conda.~N~ by mv --backup=numbered
  cp $BUILT $PKG.new
  mv --backup=numbered $PKG.new $PKG
  msg "$FLAVOR: copied to $PKG"

  # Timing for this package, next to it in pkgs/
  # An older .time file is kept as .time.~N~ by mv --backup=numbered
  TIME_FILE=${PKG%.conda}.time
  write-stats > $TIME_FILE.new
  mv --backup=numbered $TIME_FILE.new $TIME_FILE
  msg "$FLAVOR: timing in $TIME_FILE"
done

msg "DONE: py$V"
