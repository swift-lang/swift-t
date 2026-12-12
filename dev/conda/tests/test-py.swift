import io;
import python;

main
{
  s = python("x = 2 + 2", "str(x)");
  printf("python: %s", s);
}
