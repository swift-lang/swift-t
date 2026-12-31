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


# Check Turbine's report of Python exceptions.
#
# python-exception.x runs failing Python code through
# python_eval(); this script checks the report that Turbine prints.
# A report is checked against the best that the Python version
# can produce, using the traceback module.  What each version can
# report (found by experiment, with the same code on 3.11 to 3.15):
#
#   3.11  stack with source lines, chained exceptions, notes,
#           exception groups, carets under the failing part of
#           a line
#   3.12  + suggestions ("Did you mean")
#   3.13  + carets under a failing whole line
#
# A newer Python may report more: this only checks that the items
# above are present, and never that anything else is absent.

set -x

source tests/test-helpers.sh

TESTS=$( dirname $0 )

THIS=$0
BIN=${THIS%.sh}.x
OUTPUT=${THIS%.sh}.out

${TESTS}/runbin.zsh ${BIN} >& ${OUTPUT}
[[ ${?} == 0 ]] || test_result 1

if grep -q "PYTHON: not configured" ${OUTPUT}
then
  echo "Python not configured: nothing to check"
  test_result 0
fi

VERSION=$( grep -o -E 'PYTHON_VERSION: [0-9]+\.[0-9]+' ${OUTPUT} | \
           head -1 | cut -d ' ' -f 2 )
[[ -n ${VERSION} ]] || test_result 1
# Python 3 only: Python 2 is not supported.  MINOR is x in 3.x
MINOR=${VERSION#*.}
echo "Python version: ${VERSION}"

MISSING=0

# expect PATTERN DESCRIPTION
# Report the pattern if it is not in the output
expect()
{
  if ! grep -q -E -e "$1" ${OUTPUT}
  then
    echo "MISSING: $2: $1"
    (( MISSING++ ))
  fi
}

# expect_since MINOR PATTERN DESCRIPTION
# Python 3.MINOR is the first version that has this feature
expect_since()
{
  if (( MINOR >= $1 ))
  then
    expect "$2" "$3"
  else
    echo "not expected in Python ${VERSION}: $3"
  fi
}

# PYTHONHOME (issue #1): Unless the user set PYTHONHOME, Turbine
# uses the configured Python, even if another is first in PATH,
# and does not leave PYTHONHOME set for child processes
if [[ -z ${PYTHONHOME:-} ]]
then
  CONFIGURED=$( grep -a '^CONFIGURED_PREFIX: ' ${OUTPUT} | \
                head -1 | cut -d ' ' -f 2- )
  expect "^PYTHON_PREFIX: ${CONFIGURED}$" \
         "Python prefix is the configured prefix"
  expect '^PYTHONHOME_AFTER: unset$' \
         "PYTHONHOME not left set after initialization"
else
  echo "PYTHONHOME is set by the user: not checking the prefix"
fi

# Always: the stack, with source lines, and chained exceptions
expect 'Traceback \(most recent call last\)' "traceback header"
expect 'File "<swift-t python [0-9]+>", line [0-9]+, in nest_c' \
       "stack frame with file name, line and function"
expect 'in nest_b' "second stack frame"
expect 'in nest_a' "third stack frame"
expect 'return 1/0' "source line"
expect 'ZeroDivisionError: division by zero' "exception message"
expect 'direct cause of the following exception' "chained exception"
expect 'RuntimeError: wrapped' "chained exception, outer"
expect "NameError: name 'x_valu' is not defined" "name error"
expect "KeyError: 'errors_case_key'" "exception that is a Tcl error"
expect 'SyntaxError' "syntax error"
expect 'def syntax_error\(:' "syntax error source line"

# Python 3.11
expect_since 11 'hint: check the input' "exception note"
expect_since 11 'ExceptionGroup: eg' "exception group"
expect_since 11 'ValueError: 1' "exception group member"
expect_since 11 'TypeError: 2' "exception group member"
expect_since 11 '\^\^' "carets under part of a line"

# Python 3.12
expect_since 12 "Did you mean: 'x_value'\?" "suggestion"

# Python 3.13
if (( MINOR >= 13 ))
then
  if ! grep -A 1 -E "int\('wholeline'\)" ${OUTPUT} | grep -q '\^'
  then
    echo "MISSING: carets under a whole line"
    (( MISSING++ ))
  fi
fi

if (( MISSING > 0 ))
then
  echo "${MISSING} items missing from the Python ${VERSION}" \
       "exception report: see ${OUTPUT}"
  test_result 1
fi

test_result 0
