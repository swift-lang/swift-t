
// THIS-TEST-SHOULD-NOT-COMPILE

// Circular dependency through calls to leaf functions, which wait
// for all their inputs: a builtin with inline Tcl, and builtins
// equivalent to operators (fromint, parseInt) (issue #4)

(int o) twice(int i) "turbine" "0.0" [
  "set <<o>> [ expr {2 * <<i>>} ]"
];

int n;
string s = fromint(twice(n));
n = parseInt(s);
trace(n);
