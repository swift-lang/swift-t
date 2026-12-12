#!/bin/zsh
set -eu

# UPLOAD-ALL
# Upload every .conda package in the swift-t pkgs/ directory to Anaconda.
# The upload is done without --force, so a package that already exists on
# Anaconda is an error, and the script stops at the first failure.
# Backup files (.conda.~N~) and .time files are not uploaded.
#
# Before running, log in once with:  anaconda login
#
# Usage: upload-all.zsh [-n] [-y] [-f]
#   -n  dry run: list the packages, upload nothing
#   -y  upload without the confirmation prompt
#   -f  force: replace packages that already exist on Anaconda (upload.sh -f)

DEV_CONDA=${0:A:h}
TOP=${DEV_CONDA:h:h:h}
PKGS=$TOP/pkgs

TURBINE_TOP=${DEV_CONDA:h:h}/turbine
source $TURBINE_TOP/code/scripts/helpers.zsh

zparseopts -D -E -F n=DRY y=YES f=FORCE

msg()
{
  print "upload-all:" ${*}
}

# The anaconda client with the upload command, logged in to anaconda.org.
# upload.sh calls "anaconda" from PATH, so put this client first.
ANACONDA=/tmp/$USER/claude/Miniconda/311-B/bin/anaconda
if [[ ! -x $ANACONDA ]] \
  abort "upload-all: no anaconda client at $ANACONDA"
export PATH=${ANACONDA:h}:$PATH
UPLOAD=$DEV_CONDA/upload.sh

FILES=( $PKGS/*.conda(N) )
if (( ${#FILES} == 0 )) \
  abort "upload-all: no .conda packages in $PKGS"

msg "packages in $PKGS:" ${#FILES}
for P in $FILES
do
  msg "  ${P:t}"
done

if (( ${#DRY} )) {
  msg "dry run, nothing uploaded"
  exit
}

if (( ${#YES} == 0 )) {
  print
  printf "upload-all: upload these %d packages to Anaconda? [y/N] " ${#FILES}
  read -r ANSWER
  if [[ $ANSWER != [yY] ]] {
    print "upload-all: cancelled"
    exit 1
  }
}

for P in $FILES
do
  msg "uploading ${P:t} via upload.sh"
  # upload.sh asks CONFIRM once per file; upload-all already asked, so
  # answer with a blank line.  No -f: upload.sh fails if the package exists.
  $UPLOAD -y ${FORCE:+-f} $P
done

msg "UPLOADED PACKAGES:" ${#FILES}
