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

/*
 * tcl-python.h
 *
 *  Created on: May 22, 2013
 *      Author: wozniak
 */

#pragma once

#include <stdbool.h>

#include <tcl.h>

void tcl_python_init(Tcl_Interp* interp);

/**
   Run Python code, then evaluate an expression to get a string.
   Only available when Turbine is configured with Python.
   This is public so that the C tests can call it.
   @param persist If true, retain the Python interpreter,
                  else finalize it
   @param exceptions_are_errors If true, return TCL_ERROR on a
                                Python exception, else TCL_OK
   @param code The multiline string of Python code
   @param expr A Python expression to be evaluated to the result
   @param result Store a malloc'd result string here
   @return A Tcl return code
 */
int python_eval(bool persist, bool exceptions_are_errors,
                const char* code, const char* expr, char** result);
