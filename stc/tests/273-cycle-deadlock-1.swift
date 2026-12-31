
// THIS-TEST-SHOULD-NOT-COMPILE

// Circular dependency between copies, at the program top level:
// none of these can ever be assigned (issue #4)

int a, b, c;
a = b;
b = c;
c = a;
trace(a);
