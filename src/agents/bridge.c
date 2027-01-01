// Native lifetime of the private agent bridge. Only the bridge ends of the
// socketpairs cross exec. Its helper always sits beside the running binary.
#define _GNU_SOURCE
#define _DARWIN_C_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <glob.h>
#include <limits.h>
#include <signal.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#ifdef __APPLE__
#include <crt_externs.h>
#include <mach-o/dyld.h>
#define ENVIRON (*_NSGetEnviron())
#else
extern char **environ;
#define ENVIRON environ
#endif

enum { PROVIDERS = 4, NO_HELPER = -1, NO_AGENT = -2, NO_PYTHON = -3, FAILED = -4 };
static const char *const names[PROVIDERS] = {"codex", "opencode", "claude", "agy"};

typedef struct { char text[65536]; size_t len; } List;

// Relative and empty entries would search the working directory.
static void add(List *list, const char *dir, size_t len) {
    if (!len || dir[0] != '/' || list->len + len + 2 > sizeof list->text) return;
    for (const char *at = list->text; *at;) {
        size_t n = strcspn(at, ":");
        if (n == len && !memcmp(at, dir, len)) return;
        at += n + (at[n] == ':');
    }
    if (list->len) list->text[list->len++] = ':';
    memcpy(list->text + list->len, dir, len);
    list->text[list->len += len] = 0;
}

static void add_all(List *list, const char *path, const char *skip) {
    while (path && *path) {
        size_t n = strcspn(path, ":");
        if (!skip || strlen(skip) != n || memcmp(path, skip, n)) add(list, path, n);
        path += n + (path[n] == ':');
    }
}

static int newer(const void *a, const void *b) {
    const char *left = strrchr(*(char *const *)a, 'v'), *right = strrchr(*(char *const *)b, 'v');
    int l[3] = {0}, r[3] = {0};
    if (left) sscanf(left, "v%d.%d.%d", l, l + 1, l + 2);
    if (right) sscanf(right, "v%d.%d.%d", r, r + 1, r + 2);
    for (int i = 0; i < 3; i++) if (l[i] != r[i]) return l[i] < r[i] ? 1 : -1;
    return 0;
}

// Desktop sessions often omit the directories where agent CLIs and Node live.
static void search_path(List *list) {
    static const char *const home_dirs[] = {
        ".local/bin", ".bun/bin", ".opencode/bin", ".claude/local", ".npm-global/bin",
        ".volta/bin", ".asdf/shims", ".local/share/mise/shims", ".local/share/pnpm",
        "Library/pnpm", ".local/share/fnm/aliases/default/bin",
        "Library/Application Support/fnm/aliases/default/bin", ".cargo/bin", ".nix-profile/bin"};
    static const char *const system_dirs[] = {
        "/opt/homebrew/bin", "/usr/local/bin", "/home/linuxbrew/.linuxbrew/bin",
        "/run/current-system/sw/bin", "/snap/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"};
    add_all(list, getenv("PATH"), NULL);
    const char *home = getenv("HOME");
    if (home && home[0] == '/') {
        char dir[PATH_MAX];
        for (size_t i = 0; i < sizeof home_dirs / sizeof *home_dirs; i++) {
            int n = snprintf(dir, sizeof dir, "%s/%s", home, home_dirs[i]);
            if (n > 0 && (size_t)n < sizeof dir) add(list, dir, (size_t)n);
        }
        glob_t found = {0};
        int n = snprintf(dir, sizeof dir, "%s/.nvm/versions/node/v*", home);
        if (n > 0 && (size_t)n < sizeof dir && !glob(dir, GLOB_NOSORT, NULL, &found)) {
            qsort(found.gl_pathv, found.gl_pathc, sizeof *found.gl_pathv, newer);
            for (size_t i = 0; i < found.gl_pathc; i++) {
                n = snprintf(dir, sizeof dir, "%s/bin", found.gl_pathv[i]);
                if (n > 0 && (size_t)n < sizeof dir) add(list, dir, (size_t)n);
            }
        }
        globfree(&found);
    }
    for (size_t i = 0; i < sizeof system_dirs / sizeof *system_dirs; i++)
        add(list, system_dirs[i], strlen(system_dirs[i]));
}

static int which(const List *list, const char *name, char out[PATH_MAX]) {
    for (const char *at = list->text; *at;) {
        int len = (int)strcspn(at, ":");
        struct stat info;
        int n = snprintf(out, PATH_MAX, "%.*s/%s", len, at, name);
        if (n > 0 && n < PATH_MAX && !stat(out, &info) && S_ISREG(info.st_mode) && !access(out, X_OK)) return 1;
        at += len + (at[len] == ':');
    }
    return 0;
}

static int self(char out[PATH_MAX]) {
#ifdef __APPLE__
    char raw[PATH_MAX];
    uint32_t size = sizeof raw;
    return !_NSGetExecutablePath(raw, &size) && realpath(raw, out);
#else
    ssize_t n = readlink("/proc/self/exe", out, PATH_MAX - 1);
    if (n <= 0) return 0;
    out[n] = 0;
    return out[0] == '/';
#endif
}

// The helper must be no easier to replace than the application itself.
static int trusted(const char *dir, const char *file, uid_t owner, int mode, char out[PATH_MAX]) {
    char raw[PATH_MAX];
    struct stat info;
    int n = snprintf(raw, sizeof raw, "%s/%s", dir, file);
    return n > 0 && (size_t)n < sizeof raw && realpath(raw, out) && !stat(out, &info) &&
        S_ISREG(info.st_mode) && !(info.st_mode & S_IWOTH) && !access(out, mode) &&
        (info.st_uid == owner || info.st_uid == 0 || info.st_uid == geteuid());
}

static int private_name(const char *entry) {
    static const char *const drop[] = {
        "PATH=", "LD_LIBRARY_PATH=", "SCRATCH_UPDATES=", "SCRATCH_BOOT=", "SCRATCH_ROLLBACK=",
        "APPIMAGE=", "APPDIR=", "ARGV0=", "OWD="};
    for (size_t i = 0; i < sizeof drop / sizeof *drop; i++)
        if (!strncmp(entry, drop[i], strlen(drop[i]))) return 1;
    return 0;
}

static void drop(int *fd) {
    if (*fd >= 0) close(*fd);
    *fd = -1;
}

// Move above the target descriptors so the ordered dup2 calls cannot collide.
static int raise_fd(int *fd) {
    int next = fcntl(*fd, F_DUPFD_CLOEXEC, 16);
    drop(fd);
    *fd = next;
    return next >= 0;
}

static int open_pair(int *ui, int *bridge) {
    int pair[2];
#ifdef SOCK_CLOEXEC
    if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, pair)) return 0;
#else
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair)) return 0;
    fcntl(pair[0], F_SETFD, FD_CLOEXEC);
    fcntl(pair[1], F_SETFD, FD_CLOEXEC);
#endif
    *ui = pair[0];
    *bridge = pair[1];
    if (!raise_fd(ui) || !raise_fd(bridge)) return 0;
    int flags = fcntl(*ui, F_GETFL);
    if (flags < 0 || fcntl(*ui, F_SETFL, flags | O_NONBLOCK)) return 0;
#ifdef SO_NOSIGPIPE
    int on = 1;
    if (setsockopt(*ui, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on) ||
        setsockopt(*bridge, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on)) return 0;
#endif
    return 1;
}

static pid_t launch(char *const argv[], char *const env[], const int bridge[PROVIDERS]) {
    posix_spawn_file_actions_t files;
    posix_spawnattr_t attr;
    if (posix_spawn_file_actions_init(&files)) return -1;
    if (posix_spawnattr_init(&attr)) { posix_spawn_file_actions_destroy(&files); return -1; }
    sigset_t mask, reset;
    sigemptyset(&mask);
    sigemptyset(&reset);
    const int signals[] = {SIGPIPE, SIGINT, SIGTERM, SIGHUP, SIGQUIT, SIGCHLD};
    for (size_t i = 0; i < sizeof signals / sizeof *signals; i++) sigaddset(&reset, signals[i]);
    short flags = POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETPGROUP;
#ifdef __APPLE__
    flags |= POSIX_SPAWN_CLOEXEC_DEFAULT;
#endif
    int bad = posix_spawnattr_setflags(&attr, flags);
    bad |= posix_spawnattr_setpgroup(&attr, 0);
    bad |= posix_spawnattr_setsigmask(&attr, &mask);
    bad |= posix_spawnattr_setsigdefault(&attr, &reset);
    bad |= posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0);
    bad |= posix_spawn_file_actions_addopen(&files, 1, "/dev/null", O_WRONLY, 0);
    if (fcntl(2, F_GETFD) < 0) bad |= posix_spawn_file_actions_addopen(&files, 2, "/dev/null", O_WRONLY, 0);
#ifdef __APPLE__
    else bad |= posix_spawn_file_actions_addinherit_np(&files, 2);
#endif
    for (int i = 0; i < PROVIDERS; i++)
        if (bridge[i] >= 0) bad |= posix_spawn_file_actions_adddup2(&files, bridge[i], 3 + i);
#ifndef __APPLE__
    // An absent provider's slot may hold one of our own open files.
    for (int i = 0; i < PROVIDERS; i++)
        if (bridge[i] < 0) bad |= posix_spawn_file_actions_addclose(&files, 3 + i);
    bad |= posix_spawn_file_actions_addclosefrom_np(&files, 3 + PROVIDERS);
#endif
    pid_t pid = -1;
    if (bad || posix_spawn(&pid, argv[0], &files, &attr, argv, env)) pid = -1;
    posix_spawnattr_destroy(&attr);
    posix_spawn_file_actions_destroy(&files);
    return pid;
}

static char *copy(const uint8_t *text, size_t len) {
    if (memchr(text, 0, len)) return NULL;
    char *out = malloc(len + 1);
    if (out) { memcpy(out, text, len); out[len] = 0; }
    return out;
}

static char *absolute(const uint8_t *text, size_t len) {
    if (!len) return NULL;
    char *path = copy(text, len);
    if (!path || path[0] == '/') return path;
    char cwd[PATH_MAX], *out = NULL;
    if (getcwd(cwd, sizeof cwd) && asprintf(&out, "%s/%s", cwd, path) < 0) out = NULL;
    free(path);
    return out;
}

static int find_helper(const char *exe, char dir[PATH_MAX], char helper[PATH_MAX]) {
    struct stat app;
    if (!realpath(exe, dir) || stat(dir, &app)) return NO_HELPER;
    char *slash = strrchr(dir, '/');
    if (!slash || slash == dir) return NO_HELPER;
    *slash = 0;

    int script = 0;
    if (!trusted(dir, "bridge/scratch-bridge", app.st_uid, X_OK, helper)
#ifdef __APPLE__
        && !trusted(dir, "../Resources/bridge/scratch-bridge", app.st_uid, X_OK, helper)
#endif
    ) {
        if (!trusted(dir, "tools/agent_drafts.py", app.st_uid, R_OK, helper)) return NO_HELPER;
        script = 1;
    }

    return script;
}

#ifdef __APPLE__
// Share Chat's trusted helper resolution and CLI search order. Books have
// neither a library path nor access to the ongoing conversation sockets.
int scratch_book_command(const char *exe, char helper[PATH_MAX], char python[PATH_MAX], char **search) {
    char dir[PATH_MAX];
    int script = find_helper(exe, dir, helper);
    if (script < 0) return 0;
    List path = {0};
    search_path(&path);
    python[0] = 0;
    if (script && !which(&path, "python3", python)) return 0;
    *search = strdup(path.text);
    return *search != NULL;
}
#endif

static int32_t start(const char *exe, char *library, int32_t *ui) {
    char dir[PATH_MAX], helper[PATH_MAX], python[PATH_MAX], found[PATH_MAX];
    int script = find_helper(exe, dir, helper);
    if (script < 0) return script;
    int32_t result = FAILED;
    int bridge[PROVIDERS] = {-1, -1, -1, -1}, count = 0;
    char *path_entry = NULL, *lib_entry = NULL, **env = NULL;
    List *path = calloc(1, sizeof *path), *libs = calloc(1, sizeof *libs);
    if (!path || !libs) goto done;
    search_path(path);
    if (script && !which(path, "python3", python)) { result = NO_PYTHON; goto done; }
    // Each slot can also hold conversations using other providers. Keep
    // its history reachable after the original CLI has been uninstalled.
    for (int i = 0; i < PROVIDERS; i++) {
        if (!which(path, names[i], found)) {
            const char *slot = i == 3 ? "gemini" : names[i];
            int n = snprintf(found, sizeof found, "%s.agents/%s", library, slot);
            if (n < 0 || (size_t)n >= sizeof found || access(found, F_OK)) continue;
        }
        count++;
        if (!open_pair(&ui[i], &bridge[i])) goto done;
    }
    if (!count) { result = NO_AGENT; goto done; }

    // AppRun adds the image to the loader path. Agent CLIs need the user's own.
    add_all(libs, getenv("LD_LIBRARY_PATH"), dir);
    if (!strcmp(libs->text, "/usr/lib")) libs->text[0] = 0;
    size_t used = 0, total = 0;
    char **current = ENVIRON;
    while (current[total]) total++;
    env = calloc(total + 3, sizeof *env);
    if (!env) goto done;
    for (size_t i = 0; i < total; i++) if (!private_name(current[i])) env[used++] = current[i];
    if (asprintf(&path_entry, "PATH=%s", path->text) < 0) { path_entry = NULL; goto done; }
    env[used++] = path_entry;
    if (libs->text[0]) {
        if (asprintf(&lib_entry, "LD_LIBRARY_PATH=%s", libs->text) < 0) { lib_entry = NULL; goto done; }
        env[used++] = lib_entry;
    }

    char fds[PROVIDERS][4];
    for (int i = 0; i < PROVIDERS; i++) snprintf(fds[i], sizeof fds[i], "%d", bridge[i] < 0 ? -1 : 3 + i);
    char *argv[7 + PROVIDERS] = {0};
    int n = 0;
    if (script) { argv[n++] = python; argv[n++] = "-I"; argv[n++] = "-B"; }
    argv[n++] = helper;
    argv[n++] = "--bridge";
    argv[n++] = library;
    for (int i = 0; i < PROVIDERS; i++) argv[n++] = fds[i];
    pid_t pid = launch(argv, env, bridge);
    if (pid > 0) result = pid;
done:
    for (int i = 0; i < PROVIDERS; i++) {
        drop(&bridge[i]);
        if (result <= 0) drop(&ui[i]);
    }
    free(env);
    free(path_entry);
    free(lib_entry);
    free(path);
    free(libs);
    return result;
}

// An empty executable means this process. Tests supply a temporary install.
// Returns the child PID, or one of the negative codes above with no fds open.
int32_t scratch_bridge_start(const uint8_t *exe, size_t exe_len, const uint8_t *library,
                             size_t library_len, int32_t *ui, size_t slots) {
    if (slots != PROVIDERS) return FAILED;
    for (int i = 0; i < PROVIDERS; i++) ui[i] = -1;
    char own[PATH_MAX];
    char *app = exe_len ? copy(exe, exe_len) : self(own) ? strdup(own) : NULL;
    char *path = absolute(library, library_len);
    int32_t result = !app ? NO_HELPER : !path ? FAILED : start(app, path, ui);
    free(path);
    free(app);
    return result;
}

static int64_t bridge_now_ms(void) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return (int64_t)now.tv_sec * 1000 + now.tv_nsec / 1000000;
}

// Sleep can overshoot on a busy host. All stages share the same time origin.
// A zero deadline is a single nonblocking poll on the editor's frame path.
static int gone(pid_t pid, int64_t deadline) {
    for (;;) {
        pid_t result = waitpid(pid, NULL, WNOHANG);
        if (result == pid || (result < 0 && errno != EINTR)) return 1;
        if (!deadline) return 0;
        int64_t left = deadline - bridge_now_ms();
        if (left <= 0) return 0;
        nanosleep(&(struct timespec){0, (left < 10 ? left : 10) * 1000000}, NULL);
    }
}

// Reconnect must leave the editor responsive. Never wait between frames.
int32_t scratch_bridge_reap(int32_t pid, uint8_t stage) {
    if (pid <= 1 || gone(pid, 0)) return 1;
    if (stage == 1) kill(-pid, SIGTERM);
    if (stage == 2) kill(-pid, SIGKILL);
    return 0;
}

// Closed sockets are the normal stop request. The bridge gives its agents three
// seconds, so escalate only after that. Never signal a PID already reaped.
void scratch_bridge_stop(int32_t pid) {
    if (pid <= 1) return;
    int64_t start = bridge_now_ms();
    if (gone(pid, start + 4000)) return;
    kill(-pid, SIGTERM);
    if (gone(pid, start + 5000)) return;
    kill(-pid, SIGKILL);
    gone(pid, start + 6000);
}

// Zero is EOF or a permanent error. A negative result asks the UI to try
// again next frame. Do not carry platform-specific errno or flags into Blood.
int64_t scratch_bridge_io(int32_t fd, uint8_t *bytes, size_t len, uint8_t writing) {
    int flags = MSG_DONTWAIT;
#ifdef MSG_NOSIGNAL
    if (writing) flags |= MSG_NOSIGNAL;
#endif
    ssize_t n = writing ? send(fd, bytes, len, flags) : recv(fd, bytes, len, flags);
    if (n >= 0) return n;
    return errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR ? -1 : 0;
}
