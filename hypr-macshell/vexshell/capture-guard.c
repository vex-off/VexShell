/* capture-guard : évite que MacShell (Quickshell) perde sa connexion Wayland quand une fenêtre se ferme.
 *
 * Quickshell demande l'image d'une fenêtre (hyprland_toplevel_export_frame_v1). Si la fenêtre vient de se fermer,
 * Hyprland ignore la demande SANS créer l'objet (CToplevelExportClient::captureToplevel, Hyprland 0.57.2).
 * Quand Quickshell libère ensuite cet objet, Hyprland répond « invalid object NN » et coupe la connexion : MacShell tombe.
 *
 * Ici : tant que la copie n'a pas été demandée (donc tant que rien ne prouve que l'objet existe chez Hyprland), l'objet est
 * oublié localement sans envoyer « destroy ». libwayland garde son numéro réservé, il n'est jamais réutilisé.
 *
 * Chargé par LD_PRELOAD depuis ~/.config/macshell/env, pour MacShell uniquement.
 * Compiler : cc -O2 -Wall -shared -fPIC -o capture-guard.so capture-guard.c -lwayland-client
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include <wayland-client-core.h>

#define FRAME "hyprland_toplevel_export_frame_v1"
enum { COPY = 0, DESTROY = 1, MAX = 256 };

typedef struct wl_proxy *(*marshal_fn)(struct wl_proxy *, uint32_t, const struct wl_interface *, uint32_t, uint32_t, union wl_argument *);
static marshal_fn real;
static struct wl_proxy *pending[MAX];   /* images demandées, copie pas encore lancée */
static atomic_int count;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;

__attribute__((constructor)) static void init(void) {
    real = (marshal_fn)dlsym(RTLD_NEXT, "wl_proxy_marshal_array_flags");
    unsetenv("LD_PRELOAD");             /* les applications lancées depuis le Dock n'en héritent pas */
}

static int swap(struct wl_proxy *from, struct wl_proxy *to) {
    int found = 0;
    pthread_mutex_lock(&lock);
    for (int i = 0; i < MAX && !found; i++)
        if (pending[i] == from) { pending[i] = to; found = 1; }
    if (found) atomic_fetch_add(&count, to ? 1 : -1);
    pthread_mutex_unlock(&lock);
    return found;
}

struct wl_proxy *wl_proxy_marshal_array_flags(struct wl_proxy *proxy, uint32_t opcode, const struct wl_interface *interface,
                                              uint32_t version, uint32_t flags, union wl_argument *args) {
    if (atomic_load(&count) > 0 && (opcode == COPY || opcode == DESTROY) && !strcmp(wl_proxy_get_class(proxy), FRAME)
        && swap(proxy, NULL) && opcode == DESTROY) {
        wl_proxy_destroy(proxy);
        return NULL;
    }
    struct wl_proxy *made = real(proxy, opcode, interface, version, flags, args);
    if (made && interface && !strcmp(interface->name, FRAME)) swap(NULL, made);
    return made;
}
