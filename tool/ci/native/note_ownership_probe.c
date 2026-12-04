#define _GNU_SOURCE 1
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

// Installed under the debug target's UID. All three fixtures are forked here.
enum { LEADER, GROUP_CHILD, ESCAPED_CHILD, NPROCS };
enum { READY = 1, TERM_ACK };
enum { WORK_MS = 8000, FIXTURE_MS = 10000, CLEANUP_MS = 12000 };
enum { PREFLIGHT, BEFORE_ROOT_EXIT, AFTER_ROOT_EXIT, BEFORE_TERM, BEFORE_KILL,
       AFTER_CLEANUP, NSTAGES };
enum { MAX_PROC_ENTRIES = 32768 };

typedef struct {
    pid_t pid, parent, group, session;
    unsigned long long ticks;
} Identity;

typedef struct {
    Identity initial;
    pid_t adopted_by;
    int term_signal, kill_signal, wait_code, wait_status, reaped_status;
} Child;

typedef struct {
    int kind, role;
    pid_t pid, sender;
    int signal;
} Event;

typedef struct {
    pid_t matched[NPROCS];
    int count, numeric_entries, parsed_stats;
    int skipped_enoent, skipped_esrch, skipped_eacces, skipped_eperm;
    bool directory_read_complete, self_observed;
} Census;

typedef struct { int result, error; } WaitObservation;

typedef struct {
    long long started;
    long page_size;
    Identity self;
    Child children[NPROCS];
    Census census[NSTAGES];
    WaitObservation preflight_wait, before_adoption_waits[2];
    int events[2], release[2], output[2], error[2];
    int held_read[2], held_errno[2], data_bytes[2], final_read[2];
    int final_wait, final_errno;
} Probe;

static long long now_ms(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) < 0) _exit(90);
    return (long long)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

static int remaining(long long deadline) {
    long long left = deadline - now_ms();
    if (left <= 0) errno = ETIMEDOUT;
    return left > 0 ? (int)left : 0;
}

static void close_fd(int *fd) {
    if (*fd >= 0) close(*fd);
    *fd = -1;
}

static bool read_exact(int fd, void *buffer, size_t size, long long deadline) {
    size_t offset = 0;
    while (offset < size) {
        int timeout = remaining(deadline);
        if (timeout == 0) return false;
        struct pollfd p = {.fd = fd, .events = POLLIN};
        int ready = poll(&p, 1, timeout);
        if (ready == 0) { errno = ETIMEDOUT; return false; }
        if (ready < 0 && errno == EINTR) continue;
        if (ready < 0) return false;
        ssize_t count = read(fd, (char *)buffer + offset, size - offset);
        if (count < 0 && (errno == EINTR || errno == EAGAIN)) continue;
        if (count <= 0) return false;
        offset += (size_t)count;
    }
    return true;
}

// Only the ready and TERM-ack packets share a writer. Each write is atomic.
static void report_event(int fd, int kind, int role, const siginfo_t *info) {
    Event event = {.kind = kind, .role = role, .pid = getpid()};
    if (info) { event.sender = info->si_pid; event.signal = info->si_signo; }
    if (write(fd, &event, sizeof(event)) != (ssize_t)sizeof(event)) _exit(91);
}

static _Noreturn void fixture_child(int role, int events, int release, long long deadline,
                                    const sigset_t *term) {
    close(release);
    if (role == ESCAPED_CHILD) {
        if (setsid() < 0 || write(STDOUT_FILENO, "OUT\n", 4) != 4 ||
            write(STDERR_FILENO, "ERR\n", 4) != 4) _exit(92);
    } else {
        close(STDOUT_FILENO);
        close(STDERR_FILENO);
    }
    report_event(events, READY, role, NULL);
    int budget = remaining(deadline);
    struct timespec timeout = {.tv_sec = budget / 1000,
                               .tv_nsec = (long)(budget % 1000) * 1000000};
    siginfo_t info = {0};
    if (!budget || sigtimedwait(term, &info, &timeout) != SIGTERM) _exit(93);
    report_event(events, TERM_ACK, role, &info);
    close(events);
    // A lost supervisor cannot leave the fixture running past its own deadline.
    while ((budget = remaining(deadline)) > 0) (void)poll(NULL, 0, budget);
    _exit(94);
}

static _Noreturn void fixture_leader(Probe *p) {
    long long deadline = p->started + FIXTURE_MS;
    close_fd(&p->events[0]);
    close_fd(&p->release[1]);
    close_fd(&p->output[0]);
    close_fd(&p->error[0]);
    if (setsid() < 0 || dup2(p->output[1], STDOUT_FILENO) < 0 ||
        dup2(p->error[1], STDERR_FILENO) < 0) _exit(95);
    close_fd(&p->output[1]);
    close_fd(&p->error[1]);
    sigset_t term;
    sigemptyset(&term);
    sigaddset(&term, SIGTERM);
    if (sigprocmask(SIG_BLOCK, &term, NULL) < 0) _exit(96);
    for (int role = GROUP_CHILD; role <= ESCAPED_CHILD; ++role) {
        pid_t pid = fork();
        if (pid < 0) _exit(97);
        if (!pid) fixture_child(role, p->events[1], p->release[0], deadline, &term);
    }
    close_fd(&p->events[1]);
    char command;
    if (!read_exact(p->release[0], &command, 1, deadline) || command != 'X') _exit(98);
    _exit(23);
}

static bool read_proc(const char *path, char *buffer, size_t capacity,
                      const char **failed_operation) {
    if (failed_operation) *failed_operation = "open";
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) return false;
    if (failed_operation) *failed_operation = "read";
    size_t used = 0;
    ssize_t n = 0;
    while (used < capacity - 1) {
        n = read(fd, buffer + used, capacity - 1 - used);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) break;
        used += (size_t)n;
    }
    int saved = n < 0 ? errno : 0;
    close(fd);
    buffer[used] = '\0';
    if (used == capacity - 1) {
        saved = EOVERFLOW;
        if (failed_operation) *failed_operation = "size-limit";
    }
    errno = saved;
    return n == 0 && used < capacity - 1;
}

static bool identity(pid_t pid, Identity *id) {
    char path[64], data[2048];
    snprintf(path, sizeof(path), "/proc/%d/stat", pid);
    if (!read_proc(path, data, sizeof(data), NULL)) return false;
    char *pid_end;
    errno = 0;
    long observed_pid = strtol(data, &pid_end, 10);
    if (errno || pid_end == data || observed_pid != pid ||
        pid_end[0] != ' ' || pid_end[1] != '(') { errno = EPROTO; return false; }
    // Field 2 is parenthesized and may contain spaces and closing parentheses.
    char *end_name = strrchr(data, ')');
    if (!end_name || end_name <= pid_end + 1) { errno = EPROTO; return false; }
    char *state = NULL;
    char *token = strtok_r(end_name + 1, " \n", &state);
    id->pid = pid;
    for (int field = 3; token && field <= 22; ++field) {
        if (field >= 4 && field <= 6) {
            char *end;
            errno = 0;
            long number = strtol(token, &end, 10);
            if (errno || end == token || *end || number < 0 || number > INT_MAX) {
                errno = EPROTO; return false;
            }
            if (field == 4) id->parent = (pid_t)number;
            if (field == 5) id->group = (pid_t)number;
            if (field == 6) id->session = (pid_t)number;
        } else if (field == 22) {
            char *end;
            errno = 0;
            id->ticks = strtoull(token, &end, 10);
            if (errno || end == token || *end || !isdigit((unsigned char)*token)) {
                errno = EPROTO; return false;
            }
            return true;
        }
        token = strtok_r(NULL, " \n", &state);
    }
    errno = EPROTO;
    return false;
}

static int compare_pids(const void *left, const void *right) {
    pid_t a = *(const pid_t *)left, b = *(const pid_t *)right;
    return (a > b) - (a < b);
}

// Independent visible /proc inventory, never supplemented from known fixture
// PIDs. hidepid and read races prevent a universal-completeness claim. Every
// fixed fixture must nevertheless appear in the independently scanned set.
static bool child_census(const Probe *p, Census *c, const char *phase, long long deadline) {
    memset(c, 0, sizeof(*c));
    char path[64] = "/proc";
    const char *operation = "opendir";
    DIR *directory = opendir(path);
    int saved = directory ? 0 : errno;
    pid_t seen[MAX_PROC_ENTRIES];
    int entries = 0;
    while (directory && !saved) {
        if (!remaining(deadline)) { saved = ETIMEDOUT; operation = "deadline"; break; }
        operation = "readdir";
        snprintf(path, sizeof(path), "/proc");
        errno = 0;
        struct dirent *entry = readdir(directory);
        if (!entry) {
            saved = errno;
            c->directory_read_complete = saved == 0;
            break;
        }
        if (++entries > MAX_PROC_ENTRIES) { saved = EOVERFLOW; operation = "entry-limit"; break; }
        const char *name = entry->d_name;
        bool numeric = *name != '\0';
        for (const char *s = name; *s; ++s) numeric = numeric && *s >= '0' && *s <= '9';
        if (!numeric) continue;
        char *end;
        errno = 0;
        long value = strtol(name, &end, 10);
        if (errno || *end || value <= 0 || value > INT_MAX || *name == '0') {
            saved = EPROTO; operation = "pid-parse"; break;
        }
        pid_t pid = (pid_t)value;
        seen[c->numeric_entries++] = pid;
        snprintf(path, sizeof(path), "/proc/%d/stat", pid);
        operation = "stat-read-parse";
        Identity id;
        if (!identity(pid, &id)) {
            int failure = errno;
            if (failure == ENOENT) ++c->skipped_enoent;
            else if (failure == ESRCH) ++c->skipped_esrch;
            else if (failure == EACCES) ++c->skipped_eacces;
            else if (failure == EPERM) ++c->skipped_eperm;
            else { saved = failure ? failure : EPROTO; break; }
            continue;
        }
        ++c->parsed_stats;
        if (pid == p->self.pid) {
            if (id.ticks != p->self.ticks) { saved = EPROTO; operation = "self-identity"; break; }
            c->self_observed = true;
        }
        if (id.parent != p->self.pid) continue;
        if (c->count == NPROCS) { saved = EOVERFLOW; operation = "child-limit"; break; }
        c->matched[c->count++] = pid;
    }
    if (directory && closedir(directory) < 0 && !saved) { saved = errno; operation = "closedir"; }
    if (!saved) {
        qsort(seen, (size_t)c->numeric_entries, sizeof(seen[0]), compare_pids);
        for (int i = 1; i < c->numeric_entries; ++i) {
            if (seen[i - 1] == seen[i]) { saved = EPROTO; operation = "duplicate-pid"; break; }
        }
    }
    if (!saved && (!c->directory_read_complete || !c->self_observed)) {
        saved = EPROTO; operation = "incomplete-scan";
    }
    if (!saved && !remaining(deadline)) { saved = ETIMEDOUT; operation = "deadline"; }
    if (saved && phase) fprintf(stderr,
        "ownership census phase=%s operation=%s path=%s errno=%d\n",
        phase, operation, path, saved);
    errno = saved;
    return saved == 0;
}

static const char *const census_names[NSTAGES] = {
    "preflight", "beforeRootExit", "afterRootExit", "beforeTerm", "beforeKill", "afterCleanup"
};

static bool fixed_census(Probe *p, int stage, int expected) {
    Census *c = &p->census[stage];
    if (!child_census(p, c, census_names[stage], p->started + WORK_MS)) return false;
    bool matched = c->count == expected;
    for (int role = 0; role < expected && matched; ++role) {
        int occurrences = 0;
        for (int i = 0; i < c->count; ++i)
            if (c->matched[i] == p->children[role].initial.pid) ++occurrences;
        matched = occurrences == 1;
    }
    if (!matched) {
        fprintf(stderr, "ownership census phase=%s status=fixture-set-mismatch expected=%d observed=%d\n",
                census_names[stage], expected, c->count);
        errno = EPROTO;
    }
    return matched;
}

static bool peek(pid_t pid, siginfo_t *info) {
    memset(info, 0, sizeof(*info));
    return pid > 0 && waitid(P_PID, (id_t)pid, info, WEXITED | WNOHANG | WNOWAIT) == 0;
}

static bool await_exit(Child *c, long long deadline) {
    siginfo_t info;
    int budget;
    while ((budget = remaining(deadline)) > 0) {
        if (!peek(c->initial.pid, &info)) return false;
        if (info.si_pid == c->initial.pid) {
            c->wait_code = info.si_code;
            c->wait_status = info.si_status;
            return true;
        }
        (void)poll(NULL, 0, budget < 5 ? budget : 5);
    }
    return false;
}

static bool check_owned(const Probe *p, int role) {
    const Identity *original = &p->children[role].initial;
    Identity id;
    siginfo_t info;
    if (!peek(original->pid, &info) || !identity(original->pid, &id) ||
        id.ticks != original->ticks || id.parent != p->self.pid ||
        id.group != original->group || id.session != original->session) return false;
    if (role == LEADER)
        return info.si_pid == id.pid && info.si_code == CLD_EXITED && info.si_status == 23;
    return info.si_pid == 0;
}

static bool get_events(Probe *p, int kind, long long deadline) {
    bool received[NPROCS] = {false};
    for (int i = 0; i < 2; ++i) {
        Event e;
        if (!read_exact(p->events[0], &e, sizeof(e), deadline) || e.kind != kind ||
            (e.role != GROUP_CHILD && e.role != ESCAPED_CHILD) || received[e.role]) return false;
        received[e.role] = true;
        Child *child = &p->children[e.role];
        if (kind == READY) {
            if (e.pid <= 0 || !identity(e.pid, &child->initial) ||
                child->initial.parent != p->children[LEADER].initial.pid) return false;
        } else {
            if (e.pid != child->initial.pid || e.sender != p->self.pid ||
                e.signal != SIGTERM) return false;
            child->term_signal = e.signal;
        }
    }
    return true;
}

static bool signal_fixtures(Probe *p, int sig) {
    // The unreaped zombie reserves the process group ID. Its private session
    // contains exactly its original group child. The other child has a new SID.
    for (int role = LEADER; role <= ESCAPED_CHILD; ++role)
        if (!check_owned(p, role)) return false;
    if (kill(-p->children[LEADER].initial.pid, sig) < 0 ||
        kill(p->children[ESCAPED_CHILD].initial.pid, sig) < 0) return false;
    if (sig == SIGKILL) {
        p->children[GROUP_CHILD].kill_signal = sig;
        p->children[ESCAPED_CHILD].kill_signal = sig;
    }
    return true;
}

static bool held_writer(Probe *p, int stream, int fd, const char *expected, long long deadline) {
    char marker[4];
    if (!read_exact(fd, marker, sizeof(marker), deadline) ||
        memcmp(marker, expected, sizeof(marker))) return false;
    p->data_bytes[stream] = (int)sizeof(marker);
    char extra;
    errno = 0;
    p->held_read[stream] = (int)read(fd, &extra, 1);
    p->held_errno[stream] = errno;
    return p->held_read[stream] == -1 && p->held_errno[stream] == EAGAIN;
}

#define REQUIRE(test) do { if (!(test)) { \
    fprintf(stderr, "ownership line %d: %s (errno %d)\n", __LINE__, #test, errno); \
    return false; \
} } while (0)

static bool measure(Probe *p) {
    long long deadline = p->started + WORK_MS;
    p->page_size = sysconf(_SC_PAGESIZE);
    REQUIRE(p->page_size > 0 && identity(getpid(), &p->self) && p->self.ticks > 0);
    struct sigaction sa = {.sa_handler = SIG_DFL};
    sigemptyset(&sa.sa_mask);
    REQUIRE(sigaction(SIGCHLD, &sa, NULL) == 0);
    sigset_t broken_pipe;
    sigemptyset(&broken_pipe);
    sigaddset(&broken_pipe, SIGPIPE);
    REQUIRE(sigprocmask(SIG_BLOCK, &broken_pipe, NULL) == 0);
    REQUIRE(prctl(PR_SET_CHILD_SUBREAPER, 1L, 0L, 0L, 0L) == 0);
    int enabled = 0;
    REQUIRE(prctl(PR_GET_CHILD_SUBREAPER, &enabled, 0L, 0L, 0L) == 0 && enabled == 1);
    // Both independent enumeration and a non-reaping kernel wait establish the
    // empty fixed-fixture starting state before any pipe or child is created.
    REQUIRE(fixed_census(p, PREFLIGHT, 0));
    siginfo_t preflight_info = {0};
    errno = 0;
    p->preflight_wait.result = waitid(P_ALL, 0, &preflight_info, WEXITED | WNOHANG | WNOWAIT);
    p->preflight_wait.error = errno;
    REQUIRE(p->preflight_wait.result == -1 && p->preflight_wait.error == ECHILD);
    REQUIRE(pipe2(p->events, O_CLOEXEC | O_NONBLOCK) == 0);
    REQUIRE(pipe2(p->release, O_CLOEXEC | O_NONBLOCK) == 0);
    REQUIRE(pipe2(p->output, O_CLOEXEC | O_NONBLOCK) == 0);
    REQUIRE(pipe2(p->error, O_CLOEXEC | O_NONBLOCK) == 0);
    pid_t leader = fork();
    REQUIRE(leader >= 0);
    if (!leader) fixture_leader(p);
    p->children[LEADER].initial.pid = leader;
    close_fd(&p->events[1]);
    close_fd(&p->release[0]);
    close_fd(&p->output[1]);
    close_fd(&p->error[1]);
    REQUIRE(get_events(p, READY, deadline));
    Identity *root = &p->children[LEADER].initial;
    Identity *group = &p->children[GROUP_CHILD].initial;
    Identity *escape = &p->children[ESCAPED_CHILD].initial;
    REQUIRE(identity(leader, root) && root->parent == p->self.pid);
    REQUIRE(root->group == leader && root->session == leader);
    REQUIRE(group->group == leader && group->session == leader);
    REQUIRE(escape->group == escape->pid && escape->session == escape->pid);
    REQUIRE(group->pid != escape->pid && escape->pid != leader && group->pid != leader);
    REQUIRE(fixed_census(p, BEFORE_ROOT_EXIT, 1));
    for (int role = GROUP_CHILD; role <= ESCAPED_CHILD; ++role) {
        // Same UID and ancestry do not confer direct wait ownership. The leaf
        // has not yet been adopted; no signal is sent in this negative control.
        WaitObservation *w = &p->before_adoption_waits[role - 1];
        siginfo_t info = {0};
        errno = 0;
        w->result = waitid(P_PID, (id_t)p->children[role].initial.pid, &info,
                           WEXITED | WNOHANG | WNOWAIT);
        w->error = errno;
        REQUIRE(w->result == -1 && w->error == ECHILD);
    }
    REQUIRE(write(p->release[1], "X", 1) == 1);
    close_fd(&p->release[1]);
    REQUIRE(await_exit(&p->children[LEADER], deadline));
    REQUIRE(fixed_census(p, AFTER_ROOT_EXIT, NPROCS));
    for (int role = LEADER; role <= ESCAPED_CHILD; ++role) {
        Child *c = &p->children[role];
        REQUIRE(check_owned(p, role));
        if (role != LEADER) {
            Identity adopted;
            REQUIRE(identity(c->initial.pid, &adopted) && adopted.parent == p->self.pid);
            c->adopted_by = adopted.parent;
        }
    }
    REQUIRE(held_writer(p, 0, p->output[0], "OUT\n", deadline));
    REQUIRE(held_writer(p, 1, p->error[0], "ERR\n", deadline));
    REQUIRE(fixed_census(p, BEFORE_TERM, NPROCS));
    REQUIRE(signal_fixtures(p, SIGTERM));
    REQUIRE(get_events(p, TERM_ACK, deadline));
    REQUIRE(fixed_census(p, BEFORE_KILL, NPROCS));
    REQUIRE(signal_fixtures(p, SIGKILL));
    for (int role = LEADER; role <= ESCAPED_CHILD; ++role) {
        Child *c = &p->children[role];
        REQUIRE(await_exit(c, deadline));
        REQUIRE(waitpid(c->initial.pid, &c->reaped_status, WNOHANG) == c->initial.pid);
        if (role == LEADER) {
            REQUIRE(c->wait_code == CLD_EXITED && c->wait_status == 23);
            REQUIRE(WIFEXITED(c->reaped_status) && WEXITSTATUS(c->reaped_status) == 23);
        } else {
            REQUIRE(c->wait_code == CLD_KILLED && c->wait_status == SIGKILL);
            REQUIRE(WIFSIGNALED(c->reaped_status) && WTERMSIG(c->reaped_status) == SIGKILL);
        }
    }
    char extra;
    p->final_read[0] = (int)read(p->output[0], &extra, 1);
    p->final_read[1] = (int)read(p->error[0], &extra, 1);
    REQUIRE(p->final_read[0] == 0 && p->final_read[1] == 0);
    REQUIRE(fixed_census(p, AFTER_CLEANUP, 0));
    int status;
    errno = 0;
    p->final_wait = waitpid(-1, &status, WNOHANG);
    p->final_errno = errno;
    REQUIRE(p->final_wait == -1 && p->final_errno == ECHILD && remaining(deadline) > 0);
    return true;
}

static void kill_if_owned(pid_t pid) {
    siginfo_t info;
    if (peek(pid, &info) && info.si_pid == 0) (void)kill(pid, SIGKILL);
}

static void cleanup(Probe *p) {
    close_fd(&p->release[1]);
    const long long deadline = p->started + CLEANUP_MS;
    int budget;
    while ((budget = remaining(deadline)) > 0) {
        int status;
        pid_t done = waitpid(-1, &status, WNOHANG);
        if (done < 0 && errno == ECHILD) return;
        if (done > 0) continue;
        // No negative/group signal in error recovery. waitid rechecks ownership
        // immediately before each signal, even for PIDs already partly reaped.
        for (int i = 0; i < NPROCS; ++i) kill_if_owned(p->children[i].initial.pid);
        Census census;
        if (child_census(p, &census, NULL, deadline))
            for (int i = 0; i < census.count; ++i) kill_if_owned(census.matched[i]);
        (void)poll(NULL, 0, budget < 10 ? budget : 10);
    }
    fputs("ownership cleanup deadline reached\n", stderr);
}

static void print_child(const Child *c) {
    printf("{\"pid\":%d,\"pgid\":%d,\"sid\":%d,\"startTicks\":\"%llu\","
           "\"adoptedBy\":%d,\"termSignal\":%d,\"killSignal\":%d,"
           "\"waitidCode\":%d,\"waitidStatus\":%d,\"waitStatus\":%d,\"termAcknowledged\":true}",
           c->initial.pid, c->initial.group, c->initial.session, c->initial.ticks,
           c->adopted_by, c->term_signal, c->kill_signal, c->wait_code, c->wait_status,
           c->reaped_status);
}

static void print_census(const Probe *p) {
    fputs("{\"method\":\"proc-numeric-pid-ppid\",\"claim\":\"fixed-three-fixtures\","
          "\"universalCompleteness\":false,", stdout);
    for (int stage = 0; stage < NSTAGES; ++stage) {
        const Census *c = &p->census[stage];
        printf("\"%s\":{\"matchedPids\":[", census_names[stage]);
        for (int i = 0; i < c->count; ++i) printf("%s%d", i ? "," : "", c->matched[i]);
        printf("],\"directoryReadComplete\":%s,\"selfObserved\":%s,"
               "\"numericEntries\":%d,\"parsedStats\":%d,"
               "\"skippedStats\":{\"enoent\":%d,\"esrch\":%d,\"eacces\":%d,\"eperm\":%d}},",
               c->directory_read_complete ? "true" : "false", c->self_observed ? "true" : "false",
               c->numeric_entries, c->parsed_stats, c->skipped_enoent, c->skipped_esrch,
               c->skipped_eacces, c->skipped_eperm);
    }
    printf("\"preflightWait\":{\"return\":%d,\"errno\":%d},\"beforeAdoptionWaits\":[",
           p->preflight_wait.result, p->preflight_wait.error);
    for (int role = GROUP_CHILD; role <= ESCAPED_CHILD; ++role) {
        const WaitObservation *w = &p->before_adoption_waits[role - 1];
        printf("%s{\"pid\":%d,\"return\":%d,\"errno\":%d}", role == GROUP_CHILD ? "" : ",",
               p->children[role].initial.pid, w->result, w->error);
    }
    fputs("]}", stdout);
}

static void print_success(const Probe *p) {
    const Child *root = &p->children[LEADER];
    printf("{\"schema\":1,\"scope\":\"note-uid-native-ownership\",\"uid\":%u,\"pid\":%d,"
           "\"pageSize\":%ld,\"subreaperVerified\":true,\"childCensusVerified\":true,"
           "\"wnowaitVerified\":true,\"termToKillVerified\":true,\"escapedDescendantReaped\":true,"
           "\"rootExitHeldWriterObserved\":true,\"nativeStdoutEof\":true,\"nativeStderrEof\":true,"
           "\"noChildren\":true,\"success\":true,\"observations\":{\"probeStartTicks\":\"%llu\",",
           (unsigned)getuid(), p->self.pid, p->page_size, p->self.ticks);
    printf("\"leader\":{\"pid\":%d,\"pgid\":%d,\"sid\":%d,\"startTicks\":\"%llu\","
           "\"waitidCode\":%d,\"waitidStatus\":%d,\"waitStatus\":%d,\"pinnedAtGroupKill\":true},",
           root->initial.pid, root->initial.group, root->initial.session, root->initial.ticks,
           root->wait_code, root->wait_status, root->reaped_status);
    fputs("\"groupChild\":", stdout);
    print_child(&p->children[GROUP_CHILD]);
    fputs(",\"escapedChild\":", stdout);
    print_child(&p->children[ESCAPED_CHILD]);
    fputs(",\"childCensus\":", stdout);
    print_census(p);
    printf(",\"heldPipes\":{\"stdoutRead\":%d,\"stdoutErrno\":%d,\"stderrRead\":%d,"
           "\"stderrErrno\":%d,\"stdoutBytes\":%d,\"stderrBytes\":%d},"
           "\"finalPipes\":{\"stdoutRead\":%d,\"stderrRead\":%d},"
           "\"finalWait\":{\"return\":%d,\"errno\":%d},\"elapsedMs\":%lld}}\n",
           p->held_read[0], p->held_errno[0], p->held_read[1], p->held_errno[1],
           p->data_bytes[0], p->data_bytes[1], p->final_read[0], p->final_read[1],
           p->final_wait, p->final_errno, now_ms() - p->started);
}

int main(int argc, char **argv) {
    (void)argv;
    Probe p = {.started = now_ms(), .events = {-1,-1}, .release = {-1,-1},
               .output = {-1,-1}, .error = {-1,-1}};
    if (argc != 1) { fputs("ownership takes no arguments\n", stderr); return 2; }
    if (!measure(&p)) { cleanup(&p); return 1; }
    print_success(&p);
    return fflush(stdout) == 0 && !ferror(stdout) ? 0 : 1;
}
