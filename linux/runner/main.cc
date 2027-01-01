#include <sys/stat.h>
#include "my_application.h"

int main(int argc, char** argv) {
  umask(0077);  // Private files by default, including keys and partial transfers.
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
