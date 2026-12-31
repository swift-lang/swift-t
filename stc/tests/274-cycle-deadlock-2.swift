
// THIS-TEST-SHOULD-NOT-COMPILE

// Circular dependency through operators and initializers, in a
// function (issue #4)

(int o) f(int i) {
  int c;
  int a = c * 2 + i;
  int b = -a;
  c = b - 1;
  o = c;
}

trace(f(1));
