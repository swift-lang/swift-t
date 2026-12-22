#!/bin/sh
set -e

# The app function runs on a worker of type t0
grep -q "hello$" ${TURBINE_OUTFILE}
