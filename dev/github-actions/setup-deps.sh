#!/bin/bash
# pipefail: the install below is piped through tee, which would
# otherwise hide its failure
set -eu -o pipefail

# SETUP DEPS
# Sets up system tools for a full Swift/T build
# For any matrix.os

MATRIX_OS=$1

START=$SECONDS

log()
{
  printf "setup-deps: %s\n" "$*"
}

apt-has-archive()
# True if APT can install an ordinary Ubuntu package
{
  local CANDIDATE
  CANDIDATE=$( apt-cache policy make | awk '/Candidate:/ {print $2}' )
  [[ -n $CANDIDATE && $CANDIDATE != "(none)" ]]
}

apt-add-archive()
# Add the Ubuntu archive to the APT sources.  Some GitHub runners
# start with no Ubuntu archive configured, only
# packages.microsoft.com, so no package installs.  Seen
# intermittently on ubuntu-26.04 image 20261207.648 (2026-12-10).
# Uses archive.ubuntu.com, which serves only x86_64.
{
  local CODENAME
  CODENAME=$( . /etc/os-release ; echo $VERSION_CODENAME )
  local KEYRING=/usr/share/keyrings/ubuntu-archive-keyring.gpg
  local SOURCES=/etc/apt/sources.list.d/swift-t-ubuntu-archive.sources
  log "No Ubuntu archive in APT sources: adding $SOURCES"
  sudo tee $SOURCES > /dev/null <<EOF
Types: deb
URIs: http://archive.ubuntu.com/ubuntu
Suites: $CODENAME $CODENAME-updates
Components: main universe
Signed-By: $KEYRING

Types: deb
URIs: http://security.ubuntu.com/ubuntu
Suites: $CODENAME-security
Components: main universe
Signed-By: $KEYRING
EOF
}

log "Installing dependencies for OS=$MATRIX_OS ..."

if [[ $MATRIX_OS == "ubuntu-latest" ]]
then
  log "APT update ..."
  sudo apt-get update
  if ! apt-has-archive
  then
    apt-add-archive
    sudo apt-get update
    if ! apt-has-archive
    then
      log "APT still cannot find Ubuntu packages!"
      exit 1
    fi
  fi
  log "APT update OK."
  TOOL=( sudo apt-get install --yes )
  PKGS=(
    autoconf
    libcurl4-openssl-dev
    make
    # MPICH is broken: 2025-05-02
    # https://forums.linuxmint.com/viewtopic.php?t=427785
    # mpich
    openmpi-bin
    openmpi-common
    libopenmpi-dev
    tcl-dev
    zsh
  )
elif [[ $MATRIX_OS == "macos-15" ]]
then
  TOOL=( brew install )
  PKGS=(
    autoconf
    automake
    # To resolve the sed -i problem on Mac
    gnu-sed
    make
    mpich
    swig
    tcl-tk
  )
  brew update >& tool.log
else
  log "unknown OS: $MATRIX_OS"
  exit 1
fi

if (
  set -eux
  # Install!
  ${TOOL[@]} ${PKGS[@]}
) 2>&1 | tee tool.log
then
  COUNT=${#PKGS[@]}
  T=$(( SECONDS - START ))
  log "Installed $COUNT packages in $T seconds."
else
  log "FAILED to install packages!"
  log "tool.log:"
  cat  tool.log
  exit 1
fi

# Setup Mac PATH
# Add these tools to PATH via GITHUB_PATH, one per line
if [[ $MATRIX_OS == macos-* ]]
then
  BINS=(
    /opt/homebrew/opt/gnu-sed/libexec/gnubin
    /opt/homebrew/opt/make/libexec/gnubin
    /opt/homebrew/opt/bin
  )
  echo ${BINS[@]} | fmt -w 1 >> $GITHUB_PATH
fi

(
  # Report versions
  # Need pipe to merge stdout/stderr:
  set -x
  which java javac ant python
  echo JAVA_HOME=${JAVA_HOME:-unset}
  ant    -version
  java   -version
  javac  -version
  python -V
) 2>&1 | cat
