#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <libgen.h>
#include <xf86drmMode.h>

typedef drmModePropertyPtr (*get_property_fn)(int, uint32_t);
typedef int (*atomic_add_fn)(drmModeAtomicReqPtr, uint32_t, uint32_t, uint64_t);
typedef int (*atomic_cursor_fn)(const drmModeAtomicReqPtr);
typedef int (*object_set_fn)(int, uint32_t, uint32_t, uint32_t, uint64_t);
typedef int (*connector_set_fn)(int, uint32_t, uint32_t, uint64_t);

static get_property_fn real_get_property;
static atomic_add_fn real_atomic_add;
static atomic_cursor_fn real_atomic_cursor;
static object_set_fn real_object_set;
static connector_set_fn real_connector_set;
static pthread_once_t resolve_once = PTHREAD_ONCE_INIT;
static pthread_mutex_t ids_mutex = PTHREAD_MUTEX_INITIALIZER;
static uint32_t max_bpc_ids[32];
static size_t max_bpc_count;
static int warned;

static void resolve_functions(void)
{
    real_get_property = (get_property_fn)dlsym(RTLD_NEXT, "drmModeGetProperty");
    real_atomic_add = (atomic_add_fn)dlsym(RTLD_NEXT, "drmModeAtomicAddProperty");
    real_atomic_cursor = (atomic_cursor_fn)dlsym(RTLD_NEXT, "drmModeAtomicGetCursor");
    real_object_set = (object_set_fn)dlsym(RTLD_NEXT, "drmModeObjectSetProperty");
    real_connector_set = (connector_set_fn)dlsym(RTLD_NEXT, "drmModeConnectorSetProperty");
}

static int is_max_bpc(uint32_t id)
{
    size_t i;
    int found = 0;
    pthread_mutex_lock(&ids_mutex);
    for (i = 0; i < max_bpc_count; ++i) {
        if (max_bpc_ids[i] == id) {
            found = 1;
            break;
        }
    }
    pthread_mutex_unlock(&ids_mutex);
    return found;
}

static void remember_max_bpc(uint32_t id)
{
    size_t i;
    pthread_mutex_lock(&ids_mutex);
    for (i = 0; i < max_bpc_count; ++i) {
        if (max_bpc_ids[i] == id) {
            pthread_mutex_unlock(&ids_mutex);
            return;
        }
    }
    if (max_bpc_count < sizeof(max_bpc_ids) / sizeof(max_bpc_ids[0]))
        max_bpc_ids[max_bpc_count++] = id;
    pthread_mutex_unlock(&ids_mutex);
}

static void report_drop(uint32_t id, uint64_t value)
{
    int should_print = 0;
    pthread_mutex_lock(&ids_mutex);
    if (!warned) {
        warned = 1;
        should_print = 1;
    }
    pthread_mutex_unlock(&ids_mutex);
    if (should_print)
        fprintf(stderr, "keepbpc: leaving \"max bpc\" alone (prop %u, wanted %llu)\n",
                id, (unsigned long long)value);
}

drmModePropertyPtr drmModeGetProperty(int fd, uint32_t property_id)
{
    drmModePropertyPtr result;
    pthread_once(&resolve_once, resolve_functions);
    result = real_get_property(fd, property_id);
    if (result != NULL && strcmp(result->name, "max bpc") == 0)
        remember_max_bpc(property_id);
    return result;
}

int drmModeAtomicAddProperty(drmModeAtomicReqPtr req, uint32_t object_id,
                             uint32_t property_id, uint64_t value)
{
    pthread_once(&resolve_once, resolve_functions);
    if (is_max_bpc(property_id)) {
        report_drop(property_id, value);
        return real_atomic_cursor(req);
    }
    return real_atomic_add(req, object_id, property_id, value);
}

int drmModeObjectSetProperty(int fd, uint32_t object_id, uint32_t object_type,
                             uint32_t property_id, uint64_t value)
{
    pthread_once(&resolve_once, resolve_functions);
    if (is_max_bpc(property_id)) {
        report_drop(property_id, value);
        return 0;
    }
    return real_object_set(fd, object_id, object_type, property_id, value);
}

int drmModeConnectorSetProperty(int fd, uint32_t connector_id,
                                uint32_t property_id, uint64_t value)
{
    pthread_once(&resolve_once, resolve_functions);
    if (is_max_bpc(property_id)) {
        report_drop(property_id, value);
        return 0;
    }
    return real_connector_set(fd, connector_id, property_id, value);
}

static int is_keepbpc_entry(const char *entry)
{
    const char *base = strrchr(entry, '/');
    base = base == NULL ? entry : base + 1;
    return strcmp(base, "libkeepbpc.so") == 0;
}

__attribute__((constructor)) static void keepbpc_constructor(void)
{
    const char *program = program_invocation_short_name;
    const char *preload;
    char *copy, *cursor, *entry;
    size_t output_len = 0;
    char *output;

    if (program == NULL || strcmp(program, "Hyprland") != 0)
        return;
    preload = getenv("LD_PRELOAD");
    if (preload == NULL)
        return;
    copy = strdup(preload);
    if (copy == NULL)
        return;
    output = malloc(strlen(preload) + 1);
    if (output == NULL) {
        free(copy);
        return;
    }
    output[0] = '\0';
    cursor = copy;
    while (*cursor != '\0') {
        while (*cursor == ':' || *cursor == ' ')
            ++cursor;
        if (*cursor == '\0')
            break;
        entry = cursor;
        while (*cursor != '\0' && *cursor != ':' && *cursor != ' ')
            ++cursor;
        if (*cursor != '\0')
            *cursor++ = '\0';
        if (!is_keepbpc_entry(entry)) {
            size_t entry_len = strlen(entry);
            if (output_len != 0)
                output[output_len++] = ':';
            memcpy(output + output_len, entry, entry_len);
            output_len += entry_len;
            output[output_len] = '\0';
        }
    }
    if (output_len == 0)
        unsetenv("LD_PRELOAD");
    else
        setenv("LD_PRELOAD", output, 1);
    free(output);
    free(copy);
}
