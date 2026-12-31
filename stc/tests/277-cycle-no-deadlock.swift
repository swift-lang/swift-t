
// Programs that look like circular dependencies but do not
// deadlock: these must not be reported as errors (issue #4)

import assert;

// A composite function may assign its output before it reads its
// input
(int o) out_first(int i) {
  o = 1;
  trace("out_first: i:", i);
}

// A leaf function: waits for all its inputs
(int o) twice(int i) "turbine" "0.0" [
  "set <<o>> [ expr {2 * <<i>>} ]"
];

// An ordinary chain, written out of order
int a, b, c;
a = b + 1;
b = c * 2;
c = 3;
assertEqual(a, 7, "a");

// A chain through leaf function calls, written out of order, with
// a shared dependency
int m;
string s = fromint(twice(m) + twice(m));
m = parseInt("21");
assertEqual(s, "84", "s");

// The cycle goes through a function call
int x, y;
x = out_first(y);
y = x + 1;
assertEqual(y, 2, "y");

// The cycle goes through a branch that does not run
boolean t = false;
int p, q;
if (t) {
  p = q;
} else {
  p = 5;
}
q = p + 1;
assertEqual(q, 6, "q");

// The same names in separate scopes do not form a cycle
foreach i in [1:2] {
  int u = i * 10;
  int v = u + 1;
  assertEqual(v, i * 10 + 1, "v");
}
