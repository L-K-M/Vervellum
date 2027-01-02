/* Synthetic primary owner for the launch/quit integration tests. */
#include <gio/gio.h>

static void activated(GApplication *application, gpointer user_data) {
    (void)application;
    (void)user_data;
}

static void quit_activated(GSimpleAction *action, GVariant *parameter, gpointer user_data) {
    (void)action;
    (void)parameter;
    g_application_quit(user_data);
}

int main(void) {
    GApplication *application = g_application_new(
        "ch.lkmc.Vervellum", G_APPLICATION_DEFAULT_FLAGS);
    g_signal_connect(application, "activate", G_CALLBACK(activated), NULL);
    if (g_strcmp0(g_getenv("VERVELLUM_TEST_QUIT_ACTION"), "1") == 0) {
        GSimpleAction *quit = g_simple_action_new("quit", NULL);
        g_signal_connect(quit, "activate", G_CALLBACK(quit_activated), application);
        g_action_map_add_action(G_ACTION_MAP(application), G_ACTION(quit));
    }
    GError *error = NULL;
    if (!g_application_register(application, NULL, &error)) {
        g_printerr("could not register synthetic primary: %s\n", error->message);
        g_error_free(error);
        g_object_unref(application);
        return 1;
    }
    g_application_hold(application);
    int status = g_application_run(application, 0, NULL);
    g_object_unref(application);
    return status;
}
