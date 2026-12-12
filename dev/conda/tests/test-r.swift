import io;
import R;

main
{
  s = R("x <- 2 + 2", "toString(x)");
  printf("R: %s", s);
}
