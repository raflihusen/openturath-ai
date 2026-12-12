#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif
#include <limits.h>
#include <unistd.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  FlMethodChannel* updater_channel;
  gboolean close_install_armed;
  gboolean quit_for_update_in_progress;
  gchar* close_install_exe;
  GPtrArray* close_install_args;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static void clear_armed_install(MyApplication* self) {
  self->close_install_armed = FALSE;
  g_clear_pointer(&self->close_install_exe, g_free);
  if (self->close_install_args != nullptr) {
    g_ptr_array_free(self->close_install_args, TRUE);
    self->close_install_args = nullptr;
  }
}

static void launch_close_install_if_armed(MyApplication* self) {
  if (!self->close_install_armed || self->quit_for_update_in_progress ||
      self->close_install_exe == nullptr || self->close_install_exe[0] == '\0') {
    clear_armed_install(self);
    return;
  }

  g_autoptr(GPtrArray) argv = g_ptr_array_new();
  g_ptr_array_add(argv, self->close_install_exe);
  if (self->close_install_args != nullptr) {
    for (guint i = 0; i < self->close_install_args->len; i++) {
      g_ptr_array_add(argv, g_ptr_array_index(self->close_install_args, i));
    }
  }
  g_ptr_array_add(argv, nullptr);

  gchar** envp = g_get_environ();
  envp = g_environ_unsetenv(envp, "LD_LIBRARY_PATH");
  envp = g_environ_unsetenv(envp, "LD_PRELOAD");
  envp = g_environ_unsetenv(envp, "APPDIR");
  envp = g_environ_unsetenv(envp, "APPIMAGE");

  g_autoptr(GError) error = nullptr;
  if (!g_spawn_async(nullptr, reinterpret_cast<gchar**>(argv->pdata), envp,
                     G_SPAWN_SEARCH_PATH, nullptr, nullptr, nullptr, &error)) {
    g_warning("Failed to launch armed updater: %s", error->message);
  }
  g_strfreev(envp);
  clear_armed_install(self);
}

static void updater_method_call_cb(FlMethodChannel* /*channel*/,
                                   FlMethodCall* method_call,
                                   gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(method_call);

  if (g_strcmp0(method, "quitForUpdate") == 0) {
    clear_armed_install(self);
    self->quit_for_update_in_progress = TRUE;
    g_autoptr(FlValue) ok = fl_value_new_bool(TRUE);
    fl_method_call_respond_success(method_call, ok, nullptr);
    g_application_quit(G_APPLICATION(self));
    return;
  }

  if (g_strcmp0(method, "armCloseInstall") == 0) {
    FlValue* args = fl_method_call_get_args(method_call);
    if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
      g_autoptr(FlValue) fail = fl_value_new_bool(FALSE);
      fl_method_call_respond_success(method_call, fail, nullptr);
      return;
    }
    FlValue* exe_val = fl_value_lookup_string(args, "executable");
    FlValue* cmd_args_val = fl_value_lookup_string(args, "arguments");
    if (exe_val == nullptr || fl_value_get_type(exe_val) != FL_VALUE_TYPE_STRING ||
        cmd_args_val == nullptr ||
        fl_value_get_type(cmd_args_val) != FL_VALUE_TYPE_LIST) {
      g_autoptr(FlValue) fail = fl_value_new_bool(FALSE);
      fl_method_call_respond_success(method_call, fail, nullptr);
      return;
    }
    const gchar* exe_str = fl_value_get_string(exe_val);
    if (exe_str == nullptr || exe_str[0] == '\0') {
      g_autoptr(FlValue) fail = fl_value_new_bool(FALSE);
      fl_method_call_respond_success(method_call, fail, nullptr);
      return;
    }
    clear_armed_install(self);
    self->close_install_exe = g_strdup(exe_str);
    self->close_install_args = g_ptr_array_new_with_free_func(g_free);
    size_t n = fl_value_get_length(cmd_args_val);
    for (size_t i = 0; i < n; i++) {
      FlValue* item = fl_value_get_list_value(cmd_args_val, i);
      if (item != nullptr && fl_value_get_type(item) == FL_VALUE_TYPE_STRING) {
        g_ptr_array_add(self->close_install_args,
                        g_strdup(fl_value_get_string(item)));
      }
    }
    self->close_install_armed = TRUE;
    g_autoptr(FlValue) ok = fl_value_new_bool(TRUE);
    fl_method_call_respond_success(method_call, ok, nullptr);
    return;
  }

  if (g_strcmp0(method, "disarmCloseInstall") == 0) {
    clear_armed_install(self);
    g_autoptr(FlValue) ok = fl_value_new_bool(TRUE);
    fl_method_call_respond_success(method_call, ok, nullptr);
    return;
  }

  fl_method_call_respond_not_implemented(method_call, nullptr);
}

static void apply_window_icon(GtkWindow* window) {
  char exe_path[PATH_MAX];
  ssize_t len = readlink("/proc/self/exe", exe_path, sizeof(exe_path) - 1);
  if (len <= 0) return;
  exe_path[len] = '\0';
  g_autofree gchar* exe_dir = g_path_get_dirname(exe_path);
  g_autofree gchar* icon_path =
      g_build_filename(exe_dir, "data", "id.openturath.hasyimian.png", nullptr);
  if (g_file_test(icon_path, G_FILE_TEST_IS_REGULAR)) {
    g_autoptr(GError) err = nullptr;
    gtk_window_set_icon_from_file(window, icon_path, &err);
  }
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* /*self*/, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  // Single-instance behavior: bring the existing window forward if already open.
  GList* existing_windows =
      gtk_application_get_windows(GTK_APPLICATION(application));
  if (existing_windows != nullptr) {
    gtk_window_present(GTK_WINDOW(existing_windows->data));
    return;
  }

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "Hasyimian");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "Hasyimian");
  }

  apply_window_icon(window);

  // Match OpenTurath's fixed desktop geometry: 920px fixed width x full
  // available workarea height, non-resizable.
  GdkRectangle workarea = {0, 0, 1280, 820};
  GdkDisplay* display = gtk_widget_get_display(GTK_WIDGET(window));
  if (display != nullptr) {
    GdkMonitor* monitor = gdk_display_get_primary_monitor(display);
    if (monitor == nullptr) {
      monitor = gdk_display_get_monitor(display, 0);
    }
    if (monitor != nullptr) {
      gdk_monitor_get_workarea(monitor, &workarea);
    }
  }
  const gint target_width = workarea.width > 0 && workarea.width < 920
                                ? workarea.width
                                : 920;
  const gint target_height = workarea.height > 0 ? workarea.height : 760;
  gtk_window_set_default_size(window, target_width, target_height);
  gtk_window_set_resizable(window, FALSE);
  gtk_window_move(window,
                  workarea.x + (workarea.width - target_width) / 2,
                  workarea.y);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->updater_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "id.openturath.hasyimian/updater", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->updater_channel, updater_method_call_cb, self, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  launch_close_install_if_armed(self);
  g_clear_object(&self->updater_channel);
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  clear_armed_install(self);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {
  self->updater_channel = nullptr;
  self->close_install_armed = FALSE;
  self->quit_for_update_in_progress = FALSE;
  self->close_install_exe = nullptr;
  self->close_install_args = nullptr;
}

MyApplication* my_application_new() {
  // Set the program name to the application ID so desktop environments match
  // the running window to id.openturath.hasyimian.desktop.
  g_set_prgname(APPLICATION_ID);

#if GLIB_CHECK_VERSION(2, 74, 0)
  GApplicationFlags app_flags = G_APPLICATION_DEFAULT_FLAGS;
#else
  GApplicationFlags app_flags = G_APPLICATION_FLAGS_NONE;
#endif
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     app_flags, nullptr));
}
