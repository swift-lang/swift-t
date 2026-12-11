#!/bin/zsh
set -eu
setopt PIPE_FAIL

# CONDA BUILD
# Generic wrapper around `conda build'
# Generates meta.yaml and runs `conda build'
# Generates settings.sed to edit swift-t-settings.sh
# Many exported environment variables here
#      are substituted into meta.yaml
# This script runs in the CONDA_PLATFORM subdirectory
#      and should not change directories
# A LOG is produced named CONDA_PLATFORM/conda-build.log
# You can only run 1 job concurrently per Anaconda installation
#     because of the log and
#     because of meta.yaml
# The Swift/T source must have already been put in $TMP/distro
#     via Swift/T dev/release/make-release-pkg.zsh

help()
{
  cat <<END

Options:
   conda-build.sh [-Cv] [-r RV] PLATFORM BUILD_NUMBER
   -C           : configure-only-
                  generate meta.yaml and settings.sed, then stop
   -r RV        : enable R version RV
   -v           : verbose (show meta.yaml and settings.sed)
   BUILD_NUMBER : the conda build number (integer)

END
  exit
}

C="" R="" R_VERSION=""
zparseopts -D -E -F h=HELP C=C r:=R v=VERBOSE

if (( ${#HELP} )) help

# The Swift/T Conda script directory (absolute):
DEV_CONDA=${0:A:h}

# The Swift/T Git clone:
SWIFT_T_TOP=${DEV_CONDA:h:h}
TMP=${TMP:-/tmp}

# Source helpers first so abort()/abortf()/log() are available
#        for the argument checks below:
source $DEV_CONDA/helpers.zsh
source $SWIFT_T_TOP/turbine/code/scripts/helpers.zsh

# For log():
LOG_LABEL="conda-build.sh:"

if (( ${#*} != 2 )) \
  abort "conda-build.sh: Provide CONDA_PLATFORM and BUILD_NUMBER!"

# The PLATFORM under Anaconda naming conventions:
export CONDA_PLATFORM=$1

# The conda build number (substituted into meta.yaml):
export BUILD_NUMBER=$2
# Must be a non-negative integer: catches swapped arguments, etc.
if [[ $BUILD_NUMBER != <-> ]] \
  abortf "conda-build.sh: invalid BUILD_NUMBER, got: '%s'\n" \
         $BUILD_NUMBER

log "CONDA_PLATFORM:  $CONDA_PLATFORM ${*}"
log "BUILD_NUMBER:    $BUILD_NUMBER"

# Sets SWIFT_T_VERSION:
source $SWIFT_T_TOP/dev/get-versions.sh
export SWIFT_T_VERSION
log "SWIFT/T VERSION: $SWIFT_T_VERSION"
# Setenvs PYTHON_VERSION: passed into meta.yaml: e.g. "3.12.11"
source $DEV_CONDA/get-python-version.sh
log "PYTHON_VERSION: $PYTHON_VERSION   SERIES: $PYTHON_SERIES"
# Optionally set R_VERSION from user argument:
if (( ${#R} )) export R_VERSION=${R[2]}

if [[ ! -d $DEV_CONDA/$CONDA_PLATFORM ]] \
  abortf "conda-build.sh: No such platform: '%s'\n" $CONDA_PLATFORM

cd $DEV_CONDA/$CONDA_PLATFORM

# This is passed into meta.yaml:
export DISTRO=$TMP/distro
if [[ ! -d $DISTRO ]] abort "Swift/T source not found at: $DISTRO"

# The release tarball from make-release-pkg.zsh must exist:
#     We make a hash of exactly what source went into this package:
RELEASE_TGZ=$DISTRO/swift-t-$SWIFT_T_VERSION/swift-t-$SWIFT_T_VERSION.tar.gz
if [[ ! -f $RELEASE_TGZ ]] \
  abort "Release tarball not found: $RELEASE_TGZ" \
        "Run dev/release/make-release-pkg.zsh first!"
# These are passed into meta.yaml, then into the build sandbox, then
#     reported by 'swift-t -v' (see turbine/code/configure.ac):
export CONDA_RELEASE_HASH=$( checksum $RELEASE_TGZ )
zmodload zsh/stat
zstat -H RELEASE_STAT -F "%Y-%m-%d_%H:%M" $RELEASE_TGZ
export CONDA_RELEASE_TIMESTAMP=$RELEASE_STAT[mtime]
log "CONDA_RELEASE_HASH:      $CONDA_RELEASE_HASH"
log "CONDA_RELEASE_TIMESTAMP: $CONDA_RELEASE_TIMESTAMP"

# Check that the conda-build tool in use is in the
#       selected Python installation
if ! which conda-build >& /dev/null
then
  log "could not find tool: conda-build"
  log "                     run ./setup-conda.sh"
  return 1
fi
# Look up executable:
CONDA_BUILD_TOOL=( =conda-build )
# Get its directory:
TOOLDIR=${CONDA_BUILD_TOOL:h}
# Look up executable:
PYTHON_EXE=( =python )
# Get its directory:
PYTHON_BIN=${PYTHON_EXE:h}
if [[ ${TOOLDIR} != ${PYTHON_BIN} ]] {
  print
  log "ERROR:"
  log "conda-build is not in your python directory!"
  log "            this is probably wrong!"
  log "            run ./setup-conda.sh"
  print
  log "found:"
  log "conda-build in $TOOLDIR"
  log "python      in $PYTHON_BIN"
  return 1
}

# We must set CONDA_PREFIX:
# https://github.com/ContinuumIO/anaconda-issues/issues/10156
export CONDA_PREFIX=${PYTHON_BIN:h}
log "CONDA_PREFIX: $CONDA_PREFIX"

COMMON_M4=common.m4
META_TEMPLATE=$DEV_CONDA/meta-template.yaml
SETTINGS_SED=$DEV_CONDA/settings.sed

if (( ! ${#R} )) {
  export ENABLE_R=0
  export PKG_NAME="swift-t"
} else {
  export ENABLE_R=1
  export PKG_NAME="swift-t-r"
}
log "PKG_NAME: $PKG_NAME"
if (( ${#R} )) log "WITH R:" $R_VERSION

# Check if a package with this BUILD_NUMBER already exists locally.
BLD_DIR=$CONDA_PREFIX/conda-bld/$CONDA_PLATFORM
if [[ -d $BLD_DIR ]] {
  FILENAME=${PKG_NAME}-${SWIFT_T_VERSION}
  EXISTING_PKGS=( $BLD_DIR/${FILENAME}*_${BUILD_NUMBER}.conda(N) )
  if (( ${#EXISTING_PKGS} > 0 )) {
    log "ERROR: BUILD_NUMBER=$BUILD_NUMBER found in $BLD_DIR:"
    for f in $EXISTING_PKGS
    do
      log "  package: ${f:t}"
    done
    log "You must bump the build number."
    log "This avoids cache hits and package reuse on GitHub."
    return 1
  }
}

# Default dependencies:
export USE_ANT=1
export USE_CLANG=0
export USE_GCC=1
export USE_NCURSES=0
export USE_TK=0
export USE_ZLIB=0
export USE_ZSH=1
# libpython: needed for Python 3.15 (conda-forge python 3.15.2 does not
#     depend on it, so the shared library must be requested explicitly)
export USE_LIBPYTHON=0
if [[ $PYTHON_VERSION == 3.15* ]] export USE_LIBPYTHON=1
export SPEC_MPICH="mpich-mpicc"
export SPEC_CLANG=""

# Allow platform to modify dependencies
source $DEV_CONDA/$CONDA_PLATFORM/deps.sh

# This is just for automated testing
# Provide a default value for ease of debugging:
export GITHUB_ACTIONS=${GITHUB_ACTIONS:-false}

# Export a DATE for provenance in m4-filtered files:
export DATE=${(%)DATE_FMT_S}
# Report with relative directories:
log "writing ${PWD#${SWIFT_T_TOP}/}/meta.yaml"
m4 -P -I $DEV_CONDA $COMMON_M4 $META_TEMPLATE > meta.yaml
log "writing ${PWD#${SWIFT_T_TOP}/}/settings.sed"
# This complicated expression expands during build-swift-t.sh
# It finds the actual tclsh installed in the Anaconda environment.
export USE_TCLSH='TCLSH=$(ls $PREFIX/bin/tclsh[0-9]* 2>/dev/null | head -n1)'
m4 -P -I $DEV_CONDA $COMMON_M4 $SETTINGS_SED  > settings.sed

if (( ${#VERBOSE} )) {
  echo
  log "meta.yaml:"
  cat meta.yaml
  echo
  # log "settings.sed:"
  # cat settings.sed
  # echo
}

if (( ${#C} )) {
  log "configure-only: exit."
  return
}

# Backup the old log
LOG=conda-build.log
log "LOG: $LOG"
if [[ -f $LOG ]] {
  mv -v $LOG $LOG.bak
  print
}

if (( ENABLE_R )) && [[ $CONDA_PLATFORM == "osx-arm64" ]] {
  # This is just for our emews-r:
  CHANNEL_SWIFT=( -c swift-t )
} else {
  CHANNEL_SWIFT=()
}

# Disable
# "UserWarning: The environment variable 'X' is being passed through"
export PYTHONWARNINGS="ignore::UserWarning"

if [[ $CONDA_PLATFORM == "osx-arm64" ]] {
  # Claude 2026-07-30:
  # Disable experimental sharded repodata:
  # conda_libmamba_solver's shard fetcher hits 404s on some
  #     tokenized conda.anaconda.org URLs (anaconda-anon-usage
  #     token injection collides with the CEP-16 shard fetch path),
  #     which aborts the whole build.  Fall back to classic
  #     repodata.json, which works fine.
  # The knob is conda's repodata_use_shards parameter, so the
  #     env var must be CONDA_REPODATA_USE_SHARDS.  The old
  #     CONDA_PLUGINS_USE_SHARDED_REPODATA is not a recognized
  #     conda parameter and had no effect.
  export CONDA_REPODATA_USE_SHARDS=false
}

# set +e/-e bracketing is required here: if the pipeline below were used
#     as an `if'/`while' condition instead, zsh disables errexit for
#     everything inside it (including the nested conda build), so a real
#     build failure would go undetected and BUILD: STOP would still log.
set +e
(
  log "BUILD: START"
  print
  (
    log "using python: " $( which python )
    log "using conda:  " $( which conda  )
    print

    BUILD_ARGS=( -c conda-forge
                 -c defaults
                 --dirty
                 $CHANNEL_SWIFT
                 # Suppress NumPy warning:
                  --numpy 1.26
                 .
               )

    log "conda build: purge-all ..."
    # This purge-all is extremely important:
    conda build purge-all

    log "conda build: $BUILD_ARGS ..."

    # Build the package!
    conda build $BUILD_ARGS
    # Return exit code from conda build...
  )
) |& tee $LOG
BUILD_STATUS=$pipestatus[1]
set -e

# Error analysis:
if (( BUILD_STATUS != 0 ))
then
  print
  # conda's own network client can die mid-solve
  # (fetching repodata/channel notices while solving _h_env)
  # with a bare BrokenPipeError and no traceback:
  # a transient connection reset, not a recipe/script bug.
  # Flag it clearly instead of just reporting
  # "Command exited with non-zero status 1" .
  PATTERNS=( BrokenPipeError
             "Connection broken"
             ConnectionError
             ReadTimeoutError )
  PATTERN=${(j:\|:)PATTERNS}
  if grep -q "$PATTERN" $LOG
  then
    log "BUILD FAILED: conda lost its network connection "        \
        "(repodata/notices fetch) while solving the environment." \
        "This is usually transient -- re-run the build."          \
        "See $LOG for the exact exception."
    print
  fi
  abort "conda build failed; see $LOG"
fi
print

log "BUILD: SUCCESS"

# Find the "upload" text for the PKG in the LOG,
#      this will give us the PKG file name
PKG=""
if UPLOAD=( $( grep -A 1 "anaconda upload" $LOG ) )
then
  log "UPLOAD: ${UPLOAD:-EMPTY}"
  PKG=${UPLOAD[-1]}
  log "found PKG=${PKG:-NOT_FOUND}"
fi

if [[ $PKG == "" ]] \
  abort "could not find 'anaconda upload' in the log!"

# Print metadata about the PKG
(
  print
  zmodload zsh/mathfunc zsh/stat
  print PKG=$PKG
  zstat -H A -F "%Y-%m-%d %H:%M" $PKG
  log  "TIME: ${A[mtime]}"
  printf -v T "SIZE: %.1f MB" $(( float(${A[size]}) / (1024*1024) ))
  log $T
  log "HASH:" $( checksum $PKG )
) | tee -a $LOG
print
