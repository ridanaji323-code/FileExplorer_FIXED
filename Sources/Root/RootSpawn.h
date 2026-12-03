#ifndef RootSpawn_h
#define RootSpawn_h

/// Runs `path` with root privileges (TrollStore persona technique), writing its stdout+stderr to `outPath`.
/// Returns the helper's exit code (0 = success), or a negative value if it could not be started.
int spawn_root(const char *path, char *const argv[], const char *outPath);

#endif
