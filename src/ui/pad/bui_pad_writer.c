// Writes Scratchpad draft records away from the input thread. One thread per
// record, holding at most the job it is on and the newest one after it.
//
// A record is only replaced or removed if it is the one this app last left
// there. Calls for one record come from one thread. A stopped writer keeps its
// last stamp, so the caller can still tell what is on disk.
#define _GNU_SOURCE
#define _DARWIN_C_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#ifdef __APPLE__
#include <pthread/qos.h>
#endif

enum { NO_WRITER = -1, BUSY = 1, BAD = 2 };

typedef struct { uint64_t there, len, inode, modified, changed; } Stamp;

typedef struct {
    int set, drop;
    char *bytes, *images; // Images are NUL-terminated paths, one after another.
    size_t len, images_len;
} Job;

typedef struct Writer {
    struct Writer *next;
    char *path, *temp, *dir;
    pthread_t thread;
    pthread_mutex_t lock;
    pthread_cond_t work, idle;
    int live, busy, quit, held, bad;
    Job queued;
    Stamp own;
    uint64_t done;
    char *synced; // The pictures already on disk for good.
    size_t synced_len;
} Writer;

static pthread_mutex_t registry = PTHREAD_MUTEX_INITIALIZER;
static Writer *writers;

static void job_free(Job *job) {
    free(job->bytes);
    free(job->images);
    *job = (Job){0};
}

static char *copy(const uint8_t *from, size_t n) {
    char *to = malloc(n + 1);
    if (!to) return NULL;
    if (n) memcpy(to, from, n);
    to[n] = 0;
    return to;
}

static uint64_t nanos(struct timespec t) {
    return (uint64_t)t.tv_sec * 1000000000u + (uint64_t)t.tv_nsec;
}

// False if it is unclear what is at the path.
static int stamp(const char *path, Stamp *out) {
    struct stat st;
    *out = (Stamp){0};
    if (lstat(path, &st)) return errno == ENOENT;
#ifdef __APPLE__
    struct timespec m = st.st_mtimespec, c = st.st_ctimespec;
#else
    struct timespec m = st.st_mtim, c = st.st_ctim;
#endif
    *out = (Stamp){1, (uint64_t)st.st_size, (uint64_t)st.st_ino, nanos(m), nanos(c)};
    return 1;
}

static int same(Stamp a, Stamp b) {
    if (!a.there || !b.there) return a.there == b.there;
    return a.len == b.len && a.inode == b.inode && a.modified == b.modified && a.changed == b.changed;
}

static int ours(Writer *w) {
    Stamp now;
    return stamp(w->path, &now) && same(now, w->own);
}

static int flush(int fd, int stable) {
    int n;
#ifdef __APPLE__
    do n = fcntl(fd, stable ? F_FULLFSYNC : F_BARRIERFSYNC); while (n < 0 && errno == EINTR);
    if (n >= 0) return 1;
    if (errno != ENOTSUP && errno != EINVAL && errno != ENOTTY) return 0;
    do n = fsync(fd); while (n < 0 && errno == EINTR);
#else
    do n = stable ? fsync(fd) : fdatasync(fd); while (n < 0 && errno == EINTR);
#endif
    return n == 0;
}

static int flush_dir(const char *dir) {
    int fd = open(dir, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (fd < 0) return 0;
    // Some file systems can't flush a folder. There is nothing more to do then.
    int ok = flush(fd, 1) || errno == EINVAL || errno == ENOTSUP;
    close(fd);
    return ok;
}

static char *parent(const char *path) {
    const char *slash = strrchr(path, '/');
    if (!slash) return copy((const uint8_t *)".", 1);
    return copy((const uint8_t *)path, slash == path ? 1 : (size_t)(slash - path));
}

// A record is no use without its pictures. One that is missing is reported
// when the draft is saved, so it doesn't stop the text from being kept.
static void flush_images(Writer *w, Job *job) {
    if (w->synced_len == job->images_len && (!job->images_len || !memcmp(w->synced, job->images, job->images_len))) return;
    int ok = 1;
    for (size_t at = 0; at < job->images_len; at += strlen(job->images + at) + 1) {
        const char *path = job->images + at;
        int fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
        if (fd < 0) { ok = 0; continue; }
        if (!flush(fd, 1)) ok = 0;
        close(fd);
        char *dir = parent(path);
        if (!dir || !flush_dir(dir)) ok = 0;
        free(dir);
    }
    if (!ok) return;
    free(w->synced);
    w->synced = job->images;
    w->synced_len = job->images_len;
    job->images = NULL;
    job->images_len = 0;
}

static int write_record(Writer *w, Job *job) {
    if (!ours(w)) return 0;
    flush_images(w, job);
    // Only this thread uses the name, so anything there is from a crash.
    unlink(w->temp);
    int fd = open(w->temp, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0) return 0;
    int ok = 1;
    for (size_t at = 0; ok && at < job->len;) {
        size_t left = job->len - at;
        ssize_t n = write(fd, job->bytes + at, left);
        if (n > 0) at += (size_t)n;
        else if (n == 0 || errno != EINTR) ok = 0;
    }
    ok = ok && flush(fd, 0);
    if (close(fd)) ok = 0;
    if (!ok || !ours(w) || rename(w->temp, w->path)) {
        unlink(w->temp);
        return 0;
    }
    // From here on the new record is in place, even if the folder flush fails.
    int known = stamp(w->path, &w->own);
    return flush_dir(w->dir) && known;
}

static int drop_record(Writer *w) {
    Stamp now;
    if (!stamp(w->path, &now)) return 0;
    // Someone else's record stays. It is no longer ours to replace either.
    if (w->own.there && same(now, w->own)) {
        if (unlink(w->path) && errno != ENOENT) return 0;
        flush_dir(w->dir);
    }
    w->own = (Stamp){0};
    return 1;
}

static void *work(void *arg) {
    Writer *w = arg;
    pthread_mutex_lock(&w->lock);
    for (;;) {
        while ((!w->queued.set || w->held) && !w->quit) pthread_cond_wait(&w->work, &w->lock);
        if (!w->queued.set) break;
        Job job = w->queued;
        w->queued = (Job){0};
        w->busy = 1;
        pthread_mutex_unlock(&w->lock);
        // `own` and `synced` are only read elsewhere while this isn't busy.
        int ok = job.drop ? drop_record(w) : write_record(w, &job);
        job_free(&job);
        pthread_mutex_lock(&w->lock);
        w->busy = 0;
        w->bad = !ok;
        w->done++;
        if (!w->queued.set) pthread_cond_broadcast(&w->idle);
    }
    pthread_mutex_unlock(&w->lock);
    return NULL;
}

static Writer *find(const uint8_t *path, size_t n) {
    pthread_mutex_lock(&registry);
    Writer *w = writers;
    while (w && (strlen(w->path) != n || memcmp(w->path, path, n))) w = w->next;
    pthread_mutex_unlock(&registry);
    return w;
}

static Writer *make(const uint8_t *path, size_t n) {
    Writer *w = calloc(1, sizeof *w);
    if (!w) return NULL;
    w->path = copy(path, n);
    w->dir = w->path ? parent(w->path) : NULL;
    size_t room = n + sizeof "/..writing";
    w->temp = malloc(room);
    if (!w->path || !w->dir || !w->temp) {
        free(w->path); free(w->dir); free(w->temp); free(w);
        return NULL;
    }
    const char *slash = strrchr(w->path, '/');
    int lead = slash ? (int)(slash - w->path + 1) : 0;
    snprintf(w->temp, room, "%.*s.%s.writing", lead, w->path, w->path + lead);
    pthread_mutex_init(&w->lock, NULL);
    pthread_cond_init(&w->work, NULL);
    pthread_cond_init(&w->idle, NULL);
    pthread_mutex_lock(&registry);
    w->next = writers;
    writers = w;
    pthread_mutex_unlock(&registry);
    return w;
}

static void settle(Writer *w) {
    w->held = 0;
    pthread_cond_signal(&w->work);
    while (w->live && (w->busy || w->queued.set)) pthread_cond_wait(&w->idle, &w->lock);
}

/// 1 if the record now has a writer. Starting it twice does nothing more.
int32_t scratch_draft_start(const uint8_t *path, size_t n) {
    if (!n || memchr(path, 0, n)) return 0;
    Writer *w = find(path, n);
    if (!w && !(w = make(path, n))) return 0;
    pthread_mutex_lock(&w->lock);
    if (!w->live) {
        pthread_attr_t attr;
        pthread_attr_init(&attr);
#ifdef __APPLE__
        // Closing the pad waits for this thread.
        pthread_attr_set_qos_class_np(&attr, QOS_CLASS_USER_INITIATED, 0);
#endif
        // Signals belong to the threads that were here before.
        sigset_t all, before;
        sigfillset(&all);
        pthread_sigmask(SIG_SETMASK, &all, &before);
        w->quit = w->held = 0;
        w->live = !pthread_create(&w->thread, &attr, work, w);
        pthread_sigmask(SIG_SETMASK, &before, NULL);
        pthread_attr_destroy(&attr);
    }
    int live = w->live;
    pthread_mutex_unlock(&w->lock);
    return live;
}

/// Hand over the newest record, replacing one that is still waiting. `mode` 1
/// removes the record instead. `expect` is what the caller last saw on disk, or
/// NULL to go on from the job before. 1 if accepted. Never waits for the disk,
/// unless `expect` is given while jobs are left from before.
int32_t scratch_draft_submit(const uint8_t *path, size_t n, const uint8_t *bytes, size_t len,
                             const uint8_t *images, size_t images_len, const uint64_t *expect, uint64_t mode) {
    Writer *w = find(path, n);
    if (!w) return NO_WRITER;
    Job job = {1, mode == 1, copy(bytes, len), copy(images, images_len), len, images_len};
    if (!job.bytes || !job.images) { job_free(&job); return 0; }
    pthread_mutex_lock(&w->lock);
    if (!w->live) {
        pthread_mutex_unlock(&w->lock);
        job_free(&job);
        return NO_WRITER;
    }
    if (expect) {
        // Usually idle by now. If not, finish first, or two chains would mix.
        if (w->busy || w->queued.set) settle(w);
        w->own = (Stamp){expect[0], expect[1], expect[2], expect[3], expect[4]};
        w->bad = 0;
    }
    Job old = w->queued;
    w->queued = job;
    pthread_cond_signal(&w->work);
    pthread_mutex_unlock(&w->lock);
    job_free(&old);
    return 1;
}

/// Whether jobs are left (1) and the last one to finish failed (2), or -1.
int32_t scratch_draft_state(const uint8_t *path, size_t n) {
    Writer *w = find(path, n);
    if (!w) return NO_WRITER;
    pthread_mutex_lock(&w->lock);
    int32_t state = (w->busy || w->queued.set ? BUSY : 0) | (w->bad ? BAD : 0);
    pthread_mutex_unlock(&w->lock);
    return state;
}

/// Wait until nothing is left. `out` gets the record's stamp as the writer left
/// it, and how many jobs it has done.
int32_t scratch_draft_wait(const uint8_t *path, size_t n, uint64_t *out) {
    Writer *w = find(path, n);
    if (!w) return NO_WRITER;
    pthread_mutex_lock(&w->lock);
    settle(w);
    uint64_t all[6] = {w->own.there, w->own.len, w->own.inode, w->own.modified, w->own.changed, w->done};
    memcpy(out, all, sizeof all);
    int32_t state = w->bad ? BAD : 0;
    pthread_mutex_unlock(&w->lock);
    return state;
}

/// Finish what is left and end the thread. Nothing is written after this.
int32_t scratch_draft_stop(const uint8_t *path, size_t n) {
    Writer *w = find(path, n);
    if (!w) return NO_WRITER;
    pthread_mutex_lock(&w->lock);
    int live = w->live;
    if (live) {
        settle(w);
        w->quit = 1;
        pthread_cond_signal(&w->work);
    }
    pthread_mutex_unlock(&w->lock);
    if (live) pthread_join(w->thread, NULL);
    pthread_mutex_lock(&w->lock);
    w->live = 0;
    int32_t state = w->bad ? BAD : 0;
    pthread_mutex_unlock(&w->lock);
    return state;
}

/// For tests: keep jobs waiting until the next wait or stop.
void scratch_draft_hold(const uint8_t *path, size_t n) {
    Writer *w = find(path, n);
    if (!w) return;
    pthread_mutex_lock(&w->lock);
    w->held = 1;
    pthread_mutex_unlock(&w->lock);
}
