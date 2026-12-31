// Lets 3D programs run in Hyprland inside VMware, with Hyprland exactly as Arch makes it.
// VMware's driver (vmwgfx) can hand out a surface where Hyprland expects a buffer, and refuses to close it as one. Then
// Hyprland turns the program away. This stands in front of the function that closes, and closes the surface the right way.
// Loaded by glos-session, only inside VMware. After an idea by Pascal-0x90: github.com/hyprwm/Hyprland/discussions/12966
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <xf86drm.h>

#define UNREF_SURFACE 10 // DRM_VMW_UNREF_SURFACE

int drmCloseBufferHandle(int fd, uint32_t handle) {
    static int (*real)(int, uint32_t);
    if (!real)
        real = (int (*)(int, uint32_t))dlsym(RTLD_NEXT, "drmCloseBufferHandle");
    const int result = real ? real(fd, handle) : -ENOSYS;
    if (!result)
        return 0;
    drmVersionPtr version = drmGetVersion(fd);
    const int ours = version && version->name && !strcmp(version->name, "vmwgfx");
    if (version)
        drmFreeVersion(version);
    struct { int32_t sid; uint32_t type; } surface = {(int32_t)handle, 0};
    return ours && !drmCommandWrite(fd, UNREF_SURFACE, &surface, sizeof surface) ? 0 : result;
}

// It is for Hyprland alone. What Hyprland starts should not carry it.
__attribute__((constructor)) static void alone(void) {
    if (!strcmp(program_invocation_short_name, "Hyprland"))
        unsetenv("LD_PRELOAD");
}
