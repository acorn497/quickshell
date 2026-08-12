#include <geoclue.h>
#include <glib.h>
#include <locale.h>
#include <stdio.h>

typedef struct {
        GMainLoop *loop;
        GCancellable *cancellable;
        GClueSimple *simple;
        GError *error;
} AppState;

static gboolean
on_timeout(gpointer user_data)
{
        AppState *state = user_data;
        g_cancellable_cancel(state->cancellable);
        return G_SOURCE_REMOVE;
}

static void
on_simple_ready(GObject *source, GAsyncResult *result, gpointer user_data)
{
        AppState *state = user_data;
        state->simple = gclue_simple_new_finish(result, &state->error);
        g_main_loop_quit(state->loop);
}

int
main(int argc, char **argv)
{
        const char *desktop_id = argc > 1 ? argv[1] : "quickshell";
        guint timeout_seconds = argc > 2 ? (guint) g_ascii_strtoull(argv[2], NULL, 10) : 8;
        AppState state = { 0 };
        GClueLocation *location;
        const char *description;

        setlocale(LC_ALL, "C");

        state.loop = g_main_loop_new(NULL, FALSE);
        state.cancellable = g_cancellable_new();

        gclue_simple_new(desktop_id,
                         GCLUE_ACCURACY_LEVEL_EXACT,
                         state.cancellable,
                         on_simple_ready,
                         &state);
        g_timeout_add_seconds(timeout_seconds > 0 ? timeout_seconds : 8, on_timeout, &state);
        g_main_loop_run(state.loop);

        if (state.error != NULL || state.simple == NULL) {
                if (state.error != NULL) {
                        fprintf(stderr, "geoclue-helper: %s\n", state.error->message);
                        g_error_free(state.error);
                } else {
                        fprintf(stderr, "geoclue-helper: no location client\n");
                }
                g_clear_object(&state.cancellable);
                g_main_loop_unref(state.loop);
                return 1;
        }

        location = gclue_simple_get_location(state.simple);
        if (location == NULL) {
                fprintf(stderr, "geoclue-helper: no location\n");
                g_clear_object(&state.simple);
                g_clear_object(&state.cancellable);
                g_main_loop_unref(state.loop);
                return 1;
        }

        description = gclue_location_get_description(location);
        printf("geo\t%.8f\t%.8f\t%s\n",
               gclue_location_get_latitude(location),
               gclue_location_get_longitude(location),
               description != NULL ? description : "Local");

        g_clear_object(&state.simple);
        g_clear_object(&state.cancellable);
        g_main_loop_unref(state.loop);
        return 0;
}
