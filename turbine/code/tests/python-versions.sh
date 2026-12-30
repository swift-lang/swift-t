#!/bin/bash
# Copyright 2013 University of Chicago and Argonne National Laboratory
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License


# Run the Python exception test against several Pythons.
#
# Usage (from turbine/code):
#
#   tests/python-versions.sh PREFIX...
#
# Each PREFIX is a Python installation or environment, e.g.
# /tmp/woz/Miniconda/312-Swift .  For each, this rebuilds only what
# depends on Python (tcl-python.o, the SWIG wrapper, the Turbine
# library and the test) by overriding the Python make variables:
# no re-configure is needed.  Then it runs
# tests/python-exception.sh and prints one result line per Python.
#
# At the end it rebuilds with the Python that Turbine was configured
# with, so that lib/ and the install are as they were.
#
# Notes:
# - Put the mpicc that Turbine was configured with first in PATH.
# - The Tcl library is taken from the TCLSH setting in Makefile.
# - The Python must be embeddable: python3-config --embed --ldflags
#   must name a libpython that exists.  (conda-forge Python 3.15
#   needs the separate libpython package.)
# - Output of each run: python-versions.d/NAME.out (the checker's
#   trace) and python-versions.d/NAME.report (what Turbine printed)
# - Exit status is 0 only if every Python passed.

THIS=$0
TOP=$( cd $( dirname ${THIS} )/.. && pwd )
cd ${TOP}

if (( $# == 0 ))
then
  echo "usage: tests/python-versions.sh PREFIX..."
  exit 2
fi

OUTDIR=python-versions.d
mkdir -p ${OUTDIR}

# The Tcl that Turbine was configured with: when the Python under
# test is not from the same installation, the test must still find
# this Tcl library
TCLSH=$( awk '$1 == "TCLSH" { print $3 }' Makefile )
TCL_LIBDIR=$( dirname $( dirname ${TCLSH} ) )/lib

# Files whose objects depend on the Python headers
STALE=( -W src/tcl/python/tcl-python.c
        -W src/tcl/python/python-swig_wrap.c )

# Rebuild the test for one Python
# $1: prefix of the Python, or empty for the configured one
build()
{
  local PREFIX=$1
  local OVERRIDES=()
  if [[ -n ${PREFIX} ]]
  then
    local PC=${PREFIX}/bin/python3-config
    OVERRIDES+=( "PYTHON_INCLUDE_FLAGS=$( ${PC} --includes )" )
    OVERRIDES+=( "PYTHON_LIB_FLAGS=$( ${PC} --embed --libs )" )
    OVERRIDES+=( "PYTHON_LIBDIR=${PREFIX}/lib" )
  fi
  # The test links against Python too: always relink it
  rm -f tests/python-exception.x
  make "${STALE[@]}" "${OVERRIDES[@]}" tests/python-exception.x
}

RESULT=0
for PREFIX in "$@"
do
  NAME=$( basename ${PREFIX} )
  OUT=${OUTDIR}/${NAME}.out
  VERSION=$( ${PREFIX}/bin/python --version 2>&1 )
  if ! build ${PREFIX} > ${OUTDIR}/${NAME}.build 2>&1
  then
    printf "%-20s %-14s BUILD FAILED: see %s\n" \
           ${NAME} "${VERSION}" ${OUTDIR}/${NAME}.build
    RESULT=1
    continue
  fi
  PYTHONHOME=${PREFIX} LD_LIBRARY_PATH=${TCL_LIBDIR} \
    tests/python-exception.sh > ${OUT} 2>&1
  # The test overwrites its own output each time: keep a copy
  cp tests/python-exception.out ${OUTDIR}/${NAME}.report
  if grep -q "TEST RESULT: OK" ${OUT}
  then
    printf "%-20s %-14s OK\n" ${NAME} "${VERSION}"
  else
    printf "%-20s %-14s FAILED: see %s\n" \
           ${NAME} "${VERSION}" ${OUT}
    grep -a MISSING ${OUT} | head -5
    RESULT=1
  fi
done

echo "Restoring the configured Python build..."
build "" > ${OUTDIR}/restore.build 2>&1 || \
  echo "RESTORE FAILED: see ${OUTDIR}/restore.build"

exit ${RESULT}
