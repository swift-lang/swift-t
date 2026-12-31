/*
 * Copyright 2013 University of Chicago and Argonne National Laboratory
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License
 */
/**
 * python-exception.c
 *
 * Run Python code that raises exceptions through Turbine's
 * python_eval(), which reports the exception on stdout.
 * python-exception.sh checks that report: what a good report
 * contains depends on the Python version.
 *
 * If Turbine is not configured with Python, this does nothing.
 * */

#include <config.h>

#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <tcl.h>

#include "src/tcl/python/tcl-python.h"

/** Code to run, with the text that marks it in the output */
typedef struct
{
  const char* name;
  const char* code;
  /** Python exceptions are Tcl errors: python_eval() returns
      TCL_ERROR.  Else it returns TCL_OK after reporting. */
  bool errors;
} testcase;

static const testcase cases[] =
{
  { "version",
    "import sys\n"
    "print('PYTHON_VERSION: %d.%d' % sys.version_info[:2])\n",
    false },
  /* Turbine sets PYTHONHOME to the configured Python unless the
     user set it, and removes it again after initialization.
     The checker compares this with CONFIGURED_PREFIX (issue #1) */
  { "home",
    "import sys, os\n"
    "print('PYTHON_PREFIX: %s' % sys.base_prefix)\n"
    "print('PYTHONHOME_AFTER: %s' %\n"
    "      os.environ.get('PYTHONHOME', 'unset'))\n",
    false },
  /* Three nested calls: closures, so that the lookups work with
     the separate local dictionary that Turbine uses */
  { "nested",
    "def nest_a():\n"
    "  def nest_c(): return 1/0\n"
    "  def nest_b(): return nest_c()\n"
    "  return nest_b()\n"
    "nest_a()\n", false },
  { "chained",
    "try:\n"
    "  int('x')\n"
    "except ValueError as e:\n"
    "  raise RuntimeError('wrapped') from e\n", false },
  { "note",
    "e = ValueError('bad value')\n"
    "e.add_note('hint: check the input')\n"
    "raise e\n", false },
  { "group",
    "raise ExceptionGroup('eg', [ValueError(1), TypeError(2)])\n", false },
  { "name",
    "x_value = 1\n"
    "print(x_valu)\n", false },
  { "wholeline",
    "int('wholeline')\n", false },
  { "syntax",
    "def syntax_error(:\n"
    "  pass\n", false },
  /* As python() in Swift/T does by default: the exception is
     reported and is also a Tcl error */
  { "errors",
    "raise KeyError('errors_case_key')\n", true },
};

int
main(void)
{
#if HAVE_PYTHON==1
  printf("CONFIGURED_PREFIX: %s\n", PYTHON_PREFIX);
  int ncases = sizeof(cases) / sizeof(cases[0]);
  for (int i = 0; i < ncases; i++)
  {
    printf("CASE: %s\n", cases[i].name);
    fflush(stdout);
    char* result = NULL;
    // Keep Python:
    int rc = python_eval(true, cases[i].errors,
                         cases[i].code, "'ok'", &result);
    int expected = cases[i].errors ? TCL_ERROR : TCL_OK;
    if (rc != expected)
    {
      printf("python_eval() returned %i, expected %i: case: %s\n",
             rc, expected, cases[i].name);
      return EXIT_FAILURE;
    }
    printf("RESULT: %s\n", result);
    free(result);
  }
#else
  printf("PYTHON: not configured\n");
#endif
  return EXIT_SUCCESS;
}
