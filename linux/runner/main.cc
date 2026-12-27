#include <glib.h>

#include "my_application.h"

int main(int argc, char** argv) {
  // Flutter 3.50 na Waylandzie ze sterownikiem NVIDIA pokazuje pusty lub czarny
  // obraz przy starcie i zmianie rozmiaru (flutter/flutter#195822), więc tam
  // okno idzie przez XWayland. Ustawione ręcznie GDK_BACKEND ma pierwszeństwo.
  if (g_file_test("/proc/driver/nvidia/version", G_FILE_TEST_EXISTS)) {
    g_setenv("GDK_BACKEND", "x11,wayland", FALSE);
  }
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
