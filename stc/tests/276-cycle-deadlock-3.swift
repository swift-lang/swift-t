
// THIS-TEST-SHOULD-NOT-COMPILE

// A variable that depends on itself, in a loop body: single
// assignment means that x cannot be updated (issue #4)

foreach i in [1:3] {
  int x;
  x = x + i;
  trace(x);
}
