#!/bin/bash
set -eu
set -o pipefail

# BUILD GENERIC SH
# Generic builder for all platforms
# RECIPE_DIR is the CONDA_PLATFORM directory
# Called internally by
#        "conda build" -> CONDA_PLATFORM/build.sh -> build-generic.sh
# The Swift/T build output goes into CONDA_PLATFORM/build-swift-t.log
# Puts some metadata in CONDA_PLATFORM/build-generic.log
#      link to work directory is important,
#      contains meta.yaml and Swift/T source
# If CONDA_PLATFORM-specific settings are needed, put them in
#    CONDA_PLATFORM/deps.sh

# Environment notes:
# Generally, environment variables are not inherited into here.

# PREFIX is provided by Conda
# ENABLE_R may be set by meta.yaml

# Try to force everything to stdout for correct ordering
# Also do this in PLATFORM/build.sh
# Works on Mac: 2025-10-27
exec 2>&1

log()
{
  echo "build-generic.sh:" ${*}
}

abort()
{
  log "ABORT:" ${*}
  exit 1
}

TIMESTAMP=$( date '+%Y-%m-%d %H:%M:%S' )
log "START $TIMESTAMP"

# This is in the exported Swift/T source tree
DEV_BUILD=dev/build
# This is in the builder RECIPE_DIR source tree
DEV_CONDA=$( cd $RECIPE_DIR/.. ; /bin/pwd -P )

: ${ENABLE_R:=0}
log ENABLE_R=$ENABLE_R

{
  log "TIMESTAMP:  $TIMESTAMP"
  log "BUILD_PWD:  $PWD"
  log "RECIPE_DIR: $RECIPE_DIR"
  log "SRC_DIR:    $SRC_DIR"
  log "PREFIX:     $PREFIX"
  log "ENABLE_R:   $ENABLE_R"
} > $RECIPE_DIR/build-generic.log

if [[ $CONDA_PLATFORM =~ osx-* ]]
then
  NULL=""
  ZT=""
  if [[ $CONDA_PLATFORM =~ osx-arm64 ]]
  then
    # These variables affect the mpicc/mpicxx wrappers
    export MPICH_CC=clang
    export MPICH_CXX=clang++
  fi
  export ENABLE_CONDA_LINUX=0
else
  NULL="--null"
  ZT="--zero-terminated"
  export ENABLE_CONDA_LINUX=1
  # Point the mpicc/mpicxx wrappers at the conda sysroot compilers.
  # With {{ compiler('c') }} the installed backend is
  # x86_64-conda-linux-gnu-{cc,c++}, but the mpich-mpicc wrapper defaults
  # to the stale x86_64-conda_cos6-linux-gnu-cc name (not installed),
  # which fails with exit 127. CC/CXX are set by the compiler activation.
  export MPICH_CC=${CC}
  export MPICH_CXX=${CXX}
fi
printenv ${NULL} | sort ${ZT} | tr '\0' '\n' > \
                                   $RECIPE_DIR/build-env.log

if [[ ! -d $DEV_BUILD ]]
then
  # This directory disappears under certain error conditions
  # The user must clean up the work directory
  log "Cannot find DEV_BUILD=$DEV_BUILD under $PWD"
  log "Delete this directory and the corresponding work_moved"
  log $PWD
  log "See build-generic.log for SRC_DIR"
  exit 1
fi

install -d $PREFIX/bin
install -d $PREFIX/etc
install -d $PREFIX/lib
install -d $PREFIX/scripts
install -d $PREFIX/swift-t

# Start build!
cd $DEV_BUILD
if [[ ! -f init-settings.sh ]]
then
  # OS may have cleaned up the /tmp directories
  log "Cannot find init-settings.sh!"
  log "PWD=$PWD"
  exit 1
fi
rm -fv swift-t-settings.sh
bash init-settings.sh

SETTINGS_SED=$RECIPE_DIR/settings.sed

if (( ENABLE_R == 1 ))
then
  # For the R-enabled installer, we build/install RInside into our
  #     Anaconda R installation, and install [de]activate scripts.
  # Use $PREFIX/bin/R explicitly, NOT "which R": r=VERSION is also a
  #     build: dependency (needed as a build tool), so plain "which R"
  #     can resolve to $BUILD_PREFIX/bin/R ahead of the host R on PATH.
  #     That installs RInside into the ephemeral $BUILD_PREFIX/lib/R,
  #     which is discarded after the build and never packaged, leaving
  #     libtclturbine.so (linked against it) unable to find libRInside.so
  #     at install/test time.
  echo
  log "Checking R ..."
  if [[ ! -x $PREFIX/bin/R ]]
  then
    log "Could not find $PREFIX/bin/R!"
    exit 1
  fi
  export R_HOME=$( $PREFIX/bin/R RHOME )

  log "Installing RInside into $R_HOME ..."
  (
    # Allow pipe errors here:
    #       we put token "Swift-RInside-SUCCESS" in the log:
    set +o pipefail
    $PREFIX/bin/Rscript $DEV_CONDA/install-RInside.R 2>&1 | \
      tee $RECIPE_DIR/install-RInside.log
  )
  if ! grep -q "Swift-RInside-SUCCESS" $RECIPE_DIR/install-RInside.log
  then
    abort "Installing RInside failed."
  fi
  log "Installing RInside done."

  # Copy the [de]activate scripts to $PREFIX/etc/conda/[de]activate.d.
  # This will allow them to be run on environment activation.
  for CHANGE in "activate" "deactivate"
  do
    mkdir -p "${PREFIX}/etc/conda/${CHANGE}.d"
    cp "${RECIPE_DIR}/../${CHANGE}.sh" "${PREFIX}/etc/conda/${CHANGE}.d/${PKG_NAME}_${CHANGE}.sh"
  done
fi

if [[ $CONDA_PLATFORM =~ osx-* ]] && [[ $GITHUB_ACTIONS != true  ]]
then
  # Use this syntax on Mac, unless in GitHub,
  #     where we install Homebrew gnu-sed
  #     in dev/github-actions/setup-conda
  log "using Mac sed."
  SED_I=( sed -i "''" )
else
  log "using Linux sed."
  SED_I=( sed -i )
fi

# Edit swift-t-settings
${SED_I[@]} -f $SETTINGS_SED swift-t-settings.sh

log "check aclocal"
which  aclocal # 2>&1


# Build it!
# Merge output streams to try to prevent buffering
#       problems with conda build
{
  echo
  log "check aclocal"
  which  aclocal
  log "build tools:"
  which m4 autoreconf aclocal autom4te mpicc
  m4 --version         | head -1
  # Anaconda Autoconf 2.72 is buggy
  autoreconf --version | head -1
  log "mpicc show:"
  mpicc -show
  log "mpicc version:"
  mpicc --version
  echo
  log "BUILD SWIFT-T START: $( date '+%Y-%m-%d %H:%M:%S' )"
  ./build-swift-t.sh -vv 2>&1
  log "BUILD SWIFT-T STOP:  $( date '+%Y-%m-%d %H:%M:%S' )"
} | tee $RECIPE_DIR/build-swift-t.log

# RELOCATION check: Conda relocates $PREFIX paths at install time but
# never $BUILD_PREFIX paths, and the build env does not exist after
# install.  Fail here rather than ship config scripts that point at
# it.  See the RELOCATION note in settings.sed: 2026-12-11
BAD_CONFIG=$( grep -F -l "$BUILD_PREFIX" \
                $PREFIX/swift-t/turbine/scripts/*-config.sh \
                $PREFIX/swift-t/stc/etc/*-config.sh || true )
if [[ -n $BAD_CONFIG ]]
then
  grep -F -n "$BUILD_PREFIX" $BAD_CONFIG
  abort "build env paths in installed config scripts:" $BAD_CONFIG
fi
log "relocation check: config scripts are free of build env paths"

# Setup symlinks for utilities

### BIN ###
cd $PREFIX/bin
for file in stc swift-t helpers.zsh; do
  ln -sv ../swift-t/stc/bin/$file .
done
for file in turbine; do
  ln -sv ../swift-t/turbine/bin/$file .
done

### ETC ###
cd $PREFIX/etc
for file in stc-config.sh turbine-version.txt; do
  ln -sv ../swift-t/stc/etc/$file .
done
ln -sv ../swift-t/stc/etc/version.txt stc-version.txt
ln -sv ../swift-t/stc/etc/help .
ln -sv ../swift-t/turbine/etc/version.txt .

### LIB ###
cd $PREFIX/lib
ln -sv ../swift-t/stc/lib/*.jar .

### SCRIPTS ###
cd $PREFIX/scripts
for file in turbine-config.sh; do
  ln -sv ../swift-t/turbine/scripts/$file .
done

# set -x
# ls $PREFIX/bin

log "STOP $( date '+%Y-%m-%d %H:%M:%S' )"
