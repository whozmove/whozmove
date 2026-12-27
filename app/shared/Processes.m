// Processes: running processes, the app each belongs to, the flags it started with, and running tools.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "Processes.h"
#include <libproc.h>
#include <sys/param.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <sys/wait.h>
#include <signal.h>
#include <errno.h>
#include <fcntl.h>
#include <dlfcn.h>
#include <spawn.h>
#include <poll.h>
#include <pwd.h>
#include <unistd.h>
#include <sys/socket.h>

extern char **environ;
#import "Files.h"
#import "GitReads.h"
#import "Helper.h"
#include "helper/Sandbox.h"
#import "Log.h"

BOOL ProcessAlive(pid_t pid) {
    return pid > 0 && (kill(pid, 0) == 0 || errno == EPERM);
}

// When a process started, in microseconds since 1970, or 0 if there's no such process: with its pid, it tells a
// process apart from a later one given the same pid.
long long ProcessStartedAt(pid_t pid) {
    struct kinfo_proc info;
    size_t size = sizeof(info);
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, pid};
    if (pid <= 0 || sysctl(mib, 4, &info, &size, NULL, 0) != 0 || size == 0) return 0;
    struct timeval started = info.kp_proc.p_starttime;
    return (long long)started.tv_sec * 1000000 + started.tv_usec;
}

// Whether the process that started at `started` (ProcessStartedAt) is still running: a later process given its pid
// isn't it, nor is one that has ended and not yet been collected by its parent, whose children have moved on already.
BOOL ProcessStillRunning(pid_t pid, long long started) {
    struct kinfo_proc info;
    size_t size = sizeof(info);
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, pid};
    if (pid <= 0 || sysctl(mib, 4, &info, &size, NULL, 0) != 0 || size == 0) return NO;
    struct timeval at = info.kp_proc.p_starttime;
    return info.kp_proc.p_stat != SZOMB && (long long)at.tv_sec * 1000000 + at.tv_usec == started;
}

// Whether a process is paused (Ctrl+Z in its terminal, or SIGSTOP): it's still there, but runs nothing until it's
// carried on.
BOOL ProcessStopped(pid_t pid) {
    struct kinfo_proc info;
    size_t size = sizeof(info);
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, pid};
    if (pid <= 0 || sysctl(mib, 4, &info, &size, NULL, 0) != 0 || size == 0) return NO;
    return info.kp_proc.p_stat == SSTOP;
}

// A session's process, told apart from a later one given the same pid: pid and start time.
NSString *ProcessKey(pid_t pid, NSString *procStart) {
    return [NSString stringWithFormat:@"%d %@", pid, procStart ?: @""];
}

// A process's parent, or 0 when it can't be read. sysctl, not proc_pidinfo: the latter is refused for root-owned
// ancestors such as `login`, which sits between every terminal app and its shell.
pid_t ProcessParent(pid_t pid) {
    struct kinfo_proc info;
    size_t size = sizeof(info);
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, pid};
    if (sysctl(mib, 4, &info, &size, NULL, 0) != 0 || size == 0) return 0;
    return info.kp_eproc.e_ppid;
}

// The program a process runs, by its path, or nil when there's no such process. Root-owned ones, such as `login`, can
// be read too.
NSString *ProcessPath(pid_t pid) {
    char path[PROC_PIDPATHINFO_MAXSIZE];
    int length = pid > 0 ? proc_pidpath(pid, path, sizeof path) : 0;
    return length > 0 ? [[NSString alloc] initWithBytes:path length:(NSUInteger)length encoding:NSUTF8StringEncoding]
                      : nil;
}

// The folder a process works in, as the system keeps it (never what the process says of itself), or nil when it can't
// be read: another user's process, or one that has ended.
NSString *ProcessFolder(pid_t pid) {
    struct proc_vnodepathinfo info;
    if (pid <= 0 || proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, sizeof info) != sizeof info) return nil;
    NSString *folder = @(info.pvi_cdir.vip_path);
    return folder.length ? folder : nil;
}

// Every process of this user's, each {pid, parent, name}: `name` is the short one the system keeps for it (its
// program's file name, cut to 16 letters). One read of the system's list, so it's quick enough to ask each second.
NSArray<NSDictionary *> *YourProcesses(void) {
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_UID, (int)getuid()};
    size_t size = 0;
    if (sysctl(mib, 4, NULL, &size, NULL, 0) != 0 || !size) return @[];
    // Room for processes that start between the two reads.
    size += 32 * sizeof(struct kinfo_proc);
    NSMutableData *buffer = [NSMutableData dataWithLength:size];
    if (sysctl(mib, 4, buffer.mutableBytes, &size, NULL, 0) != 0) return @[];
    const struct kinfo_proc *procs = buffer.bytes;
    NSMutableArray<NSDictionary *> *found = [NSMutableArray array];
    for (size_t i = 0; i < size / sizeof(struct kinfo_proc); i++) {
        NSString *name = [[NSString alloc] initWithBytes:procs[i].kp_proc.p_comm
                                                  length:strnlen(procs[i].kp_proc.p_comm, MAXCOMLEN)
                                                encoding:NSUTF8StringEncoding] ?: @"";
        [found addObject:@{@"pid": @(procs[i].kp_proc.p_pid), @"parent": @(procs[i].kp_eproc.e_ppid), @"name": name}];
    }
    return found;
}

// The TCP sockets a process listens on, added to `into` as {port, pid, every}: `every` when it listens on every
// address (0.0.0.0, or :: for both kinds), so other devices on the network can reach it. Told apart by the socket's
// kind and state as the kernel keeps them, never by asking the network. Only this user's processes can be read.
static void AddListening(pid_t pid, NSMutableArray<NSDictionary *> *into) {
    int size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, NULL, 0);
    if (size <= 0) return;
    NSMutableData *buffer = [NSMutableData dataWithLength:(NSUInteger)size + 16 * sizeof(struct proc_fdinfo)];
    size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, buffer.mutableBytes, (int)buffer.length);
    if (size <= 0) return;
    const struct proc_fdinfo *fds = buffer.bytes;
    for (int i = 0; i < size / (int)sizeof(struct proc_fdinfo); i++) {
        if (fds[i].proc_fdtype != PROX_FDTYPE_SOCKET) continue;
        struct socket_fdinfo info;
        if (proc_pidfdinfo(pid, fds[i].proc_fd, PROC_PIDFDSOCKETINFO, &info, sizeof info) != sizeof info) continue;
        if (info.psi.soi_kind != SOCKINFO_TCP || info.psi.soi_proto.pri_tcp.tcpsi_state != TSI_S_LISTEN) continue;
        const struct in_sockinfo *in = &info.psi.soi_proto.pri_tcp.tcpsi_ini;
        int port = ntohs((uint16_t)in->insi_lport);
        BOOL every = NO;
        if (in->insi_vflag & INI_IPV6) every = IN6_IS_ADDR_UNSPECIFIED(&in->insi_laddr.ina_6);
        else if (in->insi_vflag & INI_IPV4) every = in->insi_laddr.ina_46.i46a_addr4.s_addr == 0;
        if (port > 0) [into addObject:@{@"port": @(port), @"pid": @(pid), @"every": @(every)}];
    }
}

// A process group's members, each {pid, start}: its pid and when it started, which tells it apart from a later process
// given the same pid. Blocking, but quick.
NSArray<NSDictionary *> *GroupMembers(pid_t group) {
    NSMutableArray<NSDictionary *> *members = [NSMutableArray array];
    pid_t pids[1024];
    int count = group > 0 ? proc_listpgrppids(group, pids, sizeof pids) : 0;
    for (int i = 0; i < count && i < 1024; i++) {
        long long start = ProcessStartedAt(pids[i]);
        if (start) [members addObject:@{@"pid": @(pids[i]), @"start": @(start)}];
    }
    return members;
}

// The ports these processes ({pid, start}) listen on, [{port, pid, every}], each port once (on every address if any
// socket is), lowest first. A process is read only while it's still the one it was, before and after, so a later
// process given its pid is never taken for it. Blocking, but quick.
NSArray<NSDictionary *> *ListeningOf(NSArray<NSDictionary *> *members) {
    NSMutableArray<NSDictionary *> *found = [NSMutableArray array];
    for (NSDictionary *member in members) {
        pid_t pid = [member[@"pid"] intValue];
        long long start = [member[@"start"] longLongValue];
        if (ProcessStartedAt(pid) != start) continue;
        NSMutableArray<NSDictionary *> *its = [NSMutableArray array];
        AddListening(pid, its);
        if (ProcessStartedAt(pid) == start) [found addObjectsFromArray:its];
    }
    NSMutableDictionary<NSNumber *, NSDictionary *> *byPort = [NSMutableDictionary dictionary];
    for (NSDictionary *each in found) {
        NSDictionary *had = byPort[each[@"port"]];
        if (!had || (![had[@"every"] boolValue] && [each[@"every"] boolValue])) byPort[each[@"port"]] = each;
    }
    NSMutableArray *listening = [NSMutableArray array];
    for (NSNumber *port in [byPort.allKeys sortedArrayUsingSelector:@selector(compare:)])
        [listening addObject:byPort[port]];
    return listening;
}

// Which of this user's processes listens on a TCP port, on any address, IPv4 or IPv6: {pid, start, name, every}, or
// nil when none that can be read does (another user's can't be). Its name is only ever the one macOS keeps for it
// (proc_name), else the last part of its program's path, cut to 32 letters: never its arguments or its environment.
// Read only while it's still the process it was, before and after. Blocking: it looks at every process, so it's for a
// press, not every second.
NSDictionary *PortHolder(int port) {
    if (port < 1 || port > 65535) return nil;
    int size = proc_listallpids(NULL, 0);
    if (size <= 0) return nil;
    NSMutableData *buffer = [NSMutableData dataWithLength:(NSUInteger)(size + 64) * sizeof(pid_t)];
    int count = proc_listallpids(buffer.mutableBytes, (int)buffer.length);
    const pid_t *pids = buffer.bytes;
    for (int i = 0; i < count; i++) {
        pid_t pid = pids[i];
        long long start = ProcessStartedAt(pid);
        if (pid <= 0 || !start) continue;
        NSMutableArray<NSDictionary *> *its = [NSMutableArray array];
        AddListening(pid, its);
        for (NSDictionary *each in its) {
            if ([each[@"port"] intValue] != port || ProcessStartedAt(pid) != start) continue;
            char name[2 * MAXCOMLEN + 1] = {0};
            NSString *named = proc_name(pid, name, sizeof name) > 0 ? @(name) : ProcessPath(pid).lastPathComponent;
            named = named.length > 32 ? [named substringToIndex:32] : named ?: @"";
            return @{@"pid": @(pid), @"start": @(start), @"name": named, @"every": each[@"every"] ?: @NO};
        }
    }
    return nil;
}

// The terminal device a process has, as a number (NODEV for none). With `foregroundOnly`, only while the process is in
// its terminal's foreground, so a `claude` suspended with Ctrl+Z while its shell has the terminal has none.
dev_t ProcessTerminal(pid_t pid, BOOL foregroundOnly) {
    struct kinfo_proc info;
    size_t size = sizeof(info);
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, pid};
    if (pid <= 0 || sysctl(mib, 4, &info, &size, NULL, 0) != 0 || size == 0) return NODEV;
    if (foregroundOnly && info.kp_eproc.e_pgid != info.kp_eproc.e_tpgid) return NODEV;
    return info.kp_eproc.e_tdev;
}

// A terminal device's path ("/dev/ttys012"), or nil. It's looked for through /dev, which takes most of a millisecond,
// so devices are compared as numbers, and a path is found only for a script that names one.
NSString *TerminalPath(dev_t device) {
    char name[64];
    if (device == NODEV || !devname_r(device, S_IFCHR, name, (int)sizeof name)) return nil;
    return [@"/dev/" stringByAppendingString:@(name)];
}

// The terminal device at a path ("/dev/ttys012"), as a number, or NODEV.
dev_t TerminalAt(NSString *path) {
    struct stat info;
    if (!path.length || stat(path.fileSystemRepresentation, &info) != 0 || !S_ISCHR(info.st_mode)) return NODEV;
    return info.st_rdev;
}

pid_t FirstProcessUnder(pid_t pid, BOOL (^isTop)(pid_t parent)) {
    for (pid_t up = pid; up > 1;) {
        pid_t parent = ProcessParent(up);
        if (parent <= 0) return 0;
        if (isTop(parent)) return up;
        up = parent;
    }
    return 0;
}

pid_t KeptFirstProcessUnder(NSString *kind, pid_t pid, BOOL (^isTop)(pid_t parent), dev_t *device, BOOL *walked) {
    static NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *kept;
    static NSMutableDictionary<NSString *, NSDate *> *noneAt;
    static NSLock *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        kept = [NSMutableDictionary dictionary];
        noneAt = [NSMutableDictionary dictionary];
        lock = [NSLock new];
    });
    if (walked) *walked = NO;
    *device = NODEV;
    long long started = ProcessStartedAt(pid);
    if (!started) return 0;
    NSString *key = [NSString stringWithFormat:@"%@ %@", kind, ProcessKey(pid, @(started).stringValue)];
    [lock lock];
    NSArray<NSNumber *> *was = kept[key];
    NSDate *none = noneAt[key];
    [lock unlock];
    if (was && ProcessStillRunning(was[0].intValue, was[1].longLongValue)) {
        *device = (dev_t)was[2].intValue;
        return was[0].intValue;
    }
    if (!was && none && -none.timeIntervalSinceNow < 30) return 0;
    if (walked) *walked = YES;
    pid_t first = FirstProcessUnder(pid, isTop);
    long long firstStarted = first > 0 ? ProcessStartedAt(first) : 0;
    if (firstStarted) *device = ProcessTerminal(first, NO);
    [lock lock];
    if (kept.count + noneAt.count > 500) [kept removeAllObjects], [noneAt removeAllObjects];
    kept[key] = firstStarted ? @[@(first), @(firstStarted), @(*device)] : nil;
    noneAt[key] = firstStarted ? nil : NSDate.date;
    [lock unlock];
    return firstStarted ? first : 0;
}

// The first ordinary app up a process's tree.
static NSRunningApplication *AppAbove(pid_t pid) {
    for (; pid > 1; pid = ProcessParent(pid)) {
        NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
        if (app && app.activationPolicy == NSApplicationActivationPolicyRegular) return app;
    }
    return nil;
}

// The app a terminal session runs in: the first ordinary app up its process tree. Asked about every session every
// second, from the rows' queue and the main thread, so it's kept for each process (by its pid and when it started),
// until that app quits: a process's parents don't change while it runs, unless they end. That none was found is kept
// for half a minute only, in case its app was still starting.
NSRunningApplication *OwningApp(pid_t pid) {
    static NSMutableDictionary<NSString *, id> *kept;
    static NSMutableDictionary<NSString *, NSDate *> *noneAt;
    static NSLock *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        kept = [NSMutableDictionary dictionary];
        noneAt = [NSMutableDictionary dictionary];
        lock = [NSLock new];
    });
    long long started = ProcessStartedAt(pid);
    if (!started) return nil;
    NSString *key = ProcessKey(pid, @(started).stringValue);
    [lock lock];
    NSRunningApplication *was = kept[key];
    NSDate *none = noneAt[key];
    [lock unlock];
    if (was && !was.terminated) return was;
    if (none && -none.timeIntervalSinceNow < 30) return nil;
    NSRunningApplication *app = AppAbove(pid);
    [lock lock];
    if (kept.count + noneAt.count > 500) [kept removeAllObjects], [noneAt removeAllObjects];
    kept[key] = app;
    noneAt[key] = app ? nil : NSDate.date;
    [lock unlock];
    return app;
}

// The command-line flags a process was started with (`claude --model … --effort …`), via KERN_PROCARGS2.
NSArray<NSString *> *ProcessArguments(pid_t pid) {
    int mib[3] = {CTL_KERN, KERN_PROCARGS2, pid};
    size_t size = 0;
    if (sysctl(mib, 3, NULL, &size, NULL, 0) != 0 || size < sizeof(int)) return @[];
    NSMutableData *buffer = [NSMutableData dataWithLength:size];
    if (sysctl(mib, 3, buffer.mutableBytes, &size, NULL, 0) != 0) return @[];
    const char *bytes = buffer.bytes, *end = bytes + size;
    int argc = *(const int *)bytes;
    const char *p = bytes + sizeof(int);
    p += strnlen(p, end - p);                  // executable path
    while (p < end && *p == '\0') p++;        // padding
    NSMutableArray *args = [NSMutableArray array];
    for (int i = 0; i < argc && p < end; i++) {
        size_t length = strnlen(p, end - p);
        [args addObject:[[NSString alloc] initWithBytes:p length:length encoding:NSUTF8StringEncoding] ?: @""];
        p += length + 1;
    }
    return args;
}

// A flag's value, given either as `--flag value` or as `--flag=value`.
NSString *FlagValue(NSArray<NSString *> *args, NSString *flag) {
    for (NSUInteger i = 0; i < args.count; i++) {
        if ([args[i] isEqualToString:flag] && i + 1 < args.count) return args[i + 1];
        if ([args[i] hasPrefix:[flag stringByAppendingString:@"="]])
            return [args[i] substringFromIndex:flag.length + 1];
    }
    return nil;
}

// macOS's own calls for whose permissions a program runs with, looked up as the app runs, as they're macOS's private
// ones: nil where this macOS doesn't have them. Every program the app starts goes through Spawn, so these are used
// here alone.
typedef int (*SetDisclaimCall)(posix_spawnattr_t *attributes, int disclaim);
typedef pid_t (*ResponsibleCall)(pid_t pid);

static SetDisclaimCall SetDisclaim(void) {
    static SetDisclaimCall call;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ call = (SetDisclaimCall)dlsym(RTLD_DEFAULT, "responsibility_spawnattrs_setdisclaim"); });
    return call;
}

// The process macOS counts as responsible for another, the one whose permissions (Accessibility, Full Disk Access,
// Automation, a folder's) it runs with. 0 when it can't be told.
pid_t ProcessResponsibleFor(pid_t pid) {
    static ResponsibleCall call;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        call = (ResponsibleCall)dlsym(RTLD_DEFAULT, "responsibility_get_pid_responsible_for_pid");
    });
    return call && pid > 0 ? call(pid) : 0;
}

// Sets a program up to start as its own in macOS's eyes: it asks macOS for any permission it needs in its own name,
// and the permissions you gave Whozmove stay with Whozmove. Everything it starts in turn (a repo's hooks, a project's
// scripts) is its own too, as macOS hands this on. Where this macOS has no such call, or it refuses, the program
// starts as Whozmove's, and panel.log says so, once each time the app runs.
static void StartsAsItsOwn(posix_spawnattr_t *attributes, NSString *path) {
    SetDisclaimCall call = SetDisclaim();
    int answer = call ? call(attributes, 1) : 0;
    if (call && answer == 0) return;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *why = call ? [NSString stringWithFormat:@"refused to start it as its own (%s)", strerror(answer)]
                             : @"has no way here to start a program as its own";
        LogProblem([NSString stringWithFormat:@"%@ starts with Whozmove's permissions: macOS %@",
                    path.lastPathComponent, why]);
    });
}

// Sets up the attributes a tool starts with: in a session of its own (setsid), with signals as a new program has them
// (the queue threads that call Spawn block most of them, and a tool would otherwise keep that, so it couldn't be
// stopped), with only the descriptors `files` sets up, and suspended for a background one. Unless `keepsGrants`, it
// starts as its own (StartsAsItsOwn), with none of the permissions you gave Whozmove.
static void SpawnAttributes(posix_spawnattr_t *attr, NSString *path, BOOL background, BOOL keepsGrants) {
    posix_spawnattr_init(attr);
    if (!keepsGrants) StartsAsItsOwn(attr, path);
    // A session leader's process group is its own pid, so killpg still reaches everything it started.
    // (POSIX_SPAWN_SETPGROUP alongside SETSID makes posix_spawn fail.)
    posix_spawnattr_setflags(attr, POSIX_SPAWN_SETSID | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF
                                   | POSIX_SPAWN_CLOEXEC_DEFAULT | (background ? POSIX_SPAWN_START_SUSPENDED : 0));
    sigset_t noSignals, allSignals;
    sigemptyset(&noSignals);
    sigfillset(&allSignals);
    posix_spawnattr_setsigmask(attr, &noSignals);
    posix_spawnattr_setsigdefault(attr, &allSignals);
}

// posix_spawn with the arguments as UTF-8, as typed (a path's file-system form would decompose accented letters in a
// command), and `environment` in place of this app's when given. A background one is put in the band, then let go.
static int SpawnWith(pid_t *pid, NSString *path, NSArray<NSString *> *argv,
                     NSDictionary<NSString *, NSString *> *environment, posix_spawn_file_actions_t *files,
                     posix_spawnattr_t *attr, BOOL background) {
    char **args = calloc(argv.count + 1, sizeof(char *));
    for (NSUInteger i = 0; i < argv.count; i++) args[i] = (char *)argv[i].UTF8String;
    NSMutableArray<NSString *> *pairs = [NSMutableArray array];
    for (NSString *key in environment) [pairs addObject:[NSString stringWithFormat:@"%@=%@", key, environment[key]]];
    char **env = environ;
    if (environment) {
        env = calloc(pairs.count + 1, sizeof(char *));
        for (NSUInteger i = 0; i < pairs.count; i++) env[i] = (char *)pairs[i].UTF8String;
    }
    int started = posix_spawn(pid, path.fileSystemRepresentation, files, attr, args, env);
    // Refused, it would run at full speed with nothing to show why; one already done needs no band. Either way it's let
    // go: started suspended, it would otherwise never run.
    if (started == 0 && background) {
        if (setpriority(PRIO_DARWIN_PROCESS, *pid, PRIO_DARWIN_BG) != 0 && errno != ESRCH)
            LogProblem([NSString stringWithFormat:@"%@ runs at full speed: macOS didn't put it in the background (%s)",
                        path.lastPathComponent, strerror(errno)]);
        kill(*pid, SIGCONT);
    }
    free(args);
    if (environment) free(env);
    return started;
}

// Reads the helper's report, the program's pid and posix_spawn's answer, for 5 seconds at most: 1 once it came, 0
// when the helper ended without it (it refused, or crashed), -1 when it said nothing in time.
static int ReadHelperReport(int fd, int report[2]) {
    size_t got = 0;
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5];
    while (got < 2 * sizeof(int)) {
        struct pollfd ready = {fd, POLLIN, 0};
        int waited = poll(&ready, 1, (int)MAX(0, until.timeIntervalSinceNow * 1000));
        if (waited < 0 && errno == EINTR) continue;
        if (waited == 0) return -1;
        if (waited < 0) return 0;
        ssize_t n = read(fd, (char *)report + got, 2 * sizeof(int) - got);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return 0;
        got += (size_t)n;
    }
    return 1;
}

// Puts nothing (/dev/null) on descriptor `fd`, which stays open and close-on-exec.
static void NothingOn(int fd) {
    int nothing = open("/dev/null", O_RDWR | O_CLOEXEC);
    if (nothing < 0) return;
    dup2(nothing, fd);
    fcntl(fd, F_SETFD, FD_CLOEXEC);
    close(nothing);
}

// How a program starts while Whozmove Helper can't be used, in the helper's sandbox all the same (Sandbox.h): directly,
// when this app is in a sandbox already that keeps Apple Events from it (a test's: macOS refuses a sandbox inside
// another, and what's started inherits it); through macOS's sandbox-exec with that sandbox, once it has been seen to
// work here; else directly, and the line under the header says a program that controls another app makes macOS ask.
typedef NS_ENUM(NSInteger, DirectWay) { DirectWayInherits, DirectWaySandboxExec, DirectWayMayAsk };
static NSString *const kSandboxExec = @"/usr/bin/sandbox-exec";
static DirectWay gDirectWay = -1;
static DirectWay DirectStartWay(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (AppleEventsDeniedAlready(getpid())) {
            gDirectWay = DirectWayInherits;
            return;
        }
        posix_spawn_file_actions_t files;
        posix_spawn_file_actions_init(&files);
        for (int fd = 0; fd <= 2; fd++) posix_spawn_file_actions_addopen(&files, fd, "/dev/null", O_RDWR, 0);
        posix_spawnattr_t attr;
        SpawnAttributes(&attr, kSandboxExec, NO, NO);
        pid_t pid = 0;
        int status = -1;
        if (SpawnWith(&pid, kSandboxExec, @[kSandboxExec, @"-p", @NO_APPLE_EVENTS, @"/usr/bin/true"], nil, &files, &attr,
                      NO) == 0)
            while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
        posix_spawnattr_destroy(&attr);
        posix_spawn_file_actions_destroy(&files);
        gDirectWay = WIFEXITED(status) && WEXITSTATUS(status) == 0 ? DirectWaySandboxExec : DirectWayMayAsk;
        if (gDirectWay == DirectWayMayAsk)
            LogProblem(@"sandbox-exec didn't run, so a program started without Whozmove Helper can make macOS ask to "
                       @"control another app");
    });
    return gDirectWay;
}

BOOL StartedProgramsMayAskForApps(void) {
    return gDirectWay == DirectWayMayAsk;
}

// Starts a tool with posix_spawn, its standard input, output and errors set up by `files`: in a session apart from
// this app's (Whozmove Helper's, when it starts through it), in a process group of its own, with nothing of this app's
// but what it's given (SpawnAttributes). `environment` replaces this app's when given. With
// `background`, it's in macOS's background band before it runs a single instruction, every thread of it: on the
// efficiency cores, its reads throttled, behind whatever you're doing (as `taskpolicy -b` puts a command). It starts
// suspended, is put in the band, then let go, so a busy Mac holding this app's queue up for a moment never lets it run
// outside the band. A tool doesn't take the priority of the queue it was started from. It starts through Whozmove
// Helper (above), unless `keepsGrants` says it runs with the permissions you gave Whozmove, for a tool that reads your
// files for it and needs them. `*pid` is the program's, its own process group too; `*carrier` is the process this app
// waits for and reaps: the helper, which ends as the program does, or the program itself when it starts directly.
// Returns posix_spawn's answer for the program, 0 when it started.
static int Spawn(pid_t *pid, pid_t *carrier, NSString *path, NSArray<NSString *> *arguments,
                 NSDictionary<NSString *, NSString *> *environment, posix_spawn_file_actions_t *files,
                 BOOL background, BOOL keepsGrants) {
    NSMutableArray<NSString *> *argv = [NSMutableArray arrayWithObject:path];
    [argv addObjectsFromArray:arguments];
    NSString *helper = keepsGrants ? nil : HelperToRun();
    int pair[2] = {-1, -1};
    if (helper && socketpair(AF_UNIX, SOCK_STREAM, 0, pair) != 0) helper = nil;
    int helperFailed = 0;
    if (helper) {
        fcntl(pair[0], F_SETFD, FD_CLOEXEC);
        fcntl(pair[1], F_SETFD, FD_CLOEXEC);
        // The helper's report comes on its descriptor 3, the program's own never get it (the helper closes it first).
        posix_spawn_file_actions_adddup2(files, pair[1], 3);
        posix_spawnattr_t attr;
        SpawnAttributes(&attr, helper, background, NO);
        pid_t helperPid = 0;
        int started = SpawnWith(&helperPid, helper, [@[helper.lastPathComponent] arrayByAddingObjectsFromArray:argv],
                                environment, files, &attr, background);
        posix_spawnattr_destroy(&attr);
        // This app's own copy of the helper's end is nothing from now on: the helper holds the only one, so a helper
        // that ends without a word is seen at once, and the same action gives a program started directly below
        // nothing on its descriptor 3.
        NothingOn(pair[1]);
        int report[2] = {0, 0};
        int answer = started == 0 ? ReadHelperReport(pair[0], report) : 0;
        close(pair[0]);
        if (answer == 1 && report[1] == 0 && report[0] > 0) {
            close(pair[1]);
            *pid = report[0];
            *carrier = helperPid;
            return 0;
        }
        int ended = 0;
        if (started == 0) {
            if (answer == -1) kill(helperPid, SIGKILL);
            while (waitpid(helperPid, &ended, 0) < 0 && errno == EINTR) {}
        }
        if (answer == 1) {
            close(pair[1]);
            return report[1] ? report[1] : ECHILD;
        }
        // Silent for 5 seconds, a busy Mac's as likely as the helper's: only this program fails, and the next one goes
        // through the helper again.
        if (answer == -1) {
            close(pair[1]);
            LogProblem([NSString stringWithFormat:@"Whozmove Helper said nothing in 5s, so %@ didn't start",
                        path.lastPathComponent]);
            return ETIMEDOUT;
        }
        // The helper ran nothing (macOS refused it its sandbox, it refused this copy of Whozmove, or it crashed), or
        // posix_spawn refused it: the program starts as its own directly. posix_spawn's refusal can be the caller's
        // own (a folder that has gone), so the helper is put aside only once the program has started without it.
        helperFailed = started ? started
            : WIFEXITED(ended) && WEXITSTATUS(ended) == HELPER_NO_SANDBOX ? HelperNoSandbox : HelperRefused;
    }
    // Directly, as its own: in the helper's sandbox all the same, through sandbox-exec, which becomes the program
    // (DirectStartWay), unless it keeps the permissions you gave Whozmove.
    NSString *start = path;
    NSArray<NSString *> *startArgv = argv;
    if (!keepsGrants && DirectStartWay() == DirectWaySandboxExec) {
        start = kSandboxExec;
        startArgv = [@[kSandboxExec, @"-p", @NO_APPLE_EVENTS] arrayByAddingObjectsFromArray:argv];
    }
    posix_spawnattr_t attr;
    SpawnAttributes(&attr, start, background, keepsGrants);
    int started = SpawnWith(pid, start, startArgv, environment, files, &attr, background);
    posix_spawnattr_destroy(&attr);
    if (pair[1] >= 0) close(pair[1]);
    *carrier = *pid;
    // It isn't used again until Try Again: every program starts as its own directly meanwhile.
    if (helperFailed && started == 0) HelperRanNothing(helperFailed);
    return started;
}

// For --print-started-as (app/core/main.m) alone, never for a project's program: the helper's copy started as Spawn
// starts it, but with `report` on its descriptor 3 in place of the socket pair Spawn makes (a connection to a socket
// this app listens on, say), and waited for. Its exit status, or 128 plus its signal; -1 when it couldn't start.
int HelperEndsWith(int report, NSArray<NSString *> *arguments) {
    NSString *helper = HelperToRun();
    if (!helper) return -1;
    posix_spawn_file_actions_t files;
    posix_spawn_file_actions_init(&files);
    for (int fd = 0; fd <= 2; fd++) posix_spawn_file_actions_addopen(&files, fd, "/dev/null", O_RDWR, 0);
    posix_spawn_file_actions_adddup2(&files, report, 3);
    posix_spawnattr_t attr;
    SpawnAttributes(&attr, helper, NO, NO);
    pid_t pid = 0;
    int started = SpawnWith(&pid, helper, [@[helper.lastPathComponent] arrayByAddingObjectsFromArray:arguments], nil,
                            &files, &attr, NO);
    posix_spawnattr_destroy(&attr);
    posix_spawn_file_actions_destroy(&files);
    if (started != 0) return -1;
    int status = 0;
    while (waitpid(pid, &status, 0) < 0)
        if (errno != EINTR) return -1;
    return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
}

// After the carrier has been reaped: a program the helper ran that's still there (its pid and start time; the helper
// stopped some other way than its program ending) is stopped, with all it started.
static void StopLeftBehind(pid_t pid, pid_t carrier, long long started) {
    if (pid != carrier && started && ProcessStartedAt(pid) == started) killpg(pid, SIGKILL);
}

// Starts a command-line tool that outlives this app: in a session apart from this app's (Spawn), so when launchd stops
// the app's login item, which takes the app's process group with it, the tool carries on. Its output goes to the file
// `log` (made afresh), or nowhere when that's nil. `ended`, when given, is called once it has ended (on a global
// queue), should this app still be running then. Returns its pid, or 0 if it didn't start.
pid_t SpawnDetached(NSString *path, NSArray<NSString *> *arguments, NSDictionary<NSString *, NSString *> *environment,
                    NSString *log, void (^ended)(void)) {
    posix_spawn_file_actions_t files;
    posix_spawn_file_actions_init(&files);
    posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0);
    const char *output = log ? log.fileSystemRepresentation : "/dev/null";
    posix_spawn_file_actions_addopen(&files, 1, output, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    posix_spawn_file_actions_adddup2(&files, 1, 2);
    pid_t pid = 0, carrier = 0;
    int status = Spawn(&pid, &carrier, path, arguments, environment, &files, NO, NO);
    posix_spawn_file_actions_destroy(&files);
    if (status != 0) return 0;
    long long started = ProcessStartedAt(pid);
    // Reaped when it ends, should this app still be running then, so it doesn't linger as a zombie. Told by the
    // kernel rather than waited for, which would hold a thread for as long as the tool runs. One that ended before
    // the source was set up is reaped straight away. Both go on one serial queue, so it's reaped, and `ended` called,
    // once.
    static dispatch_queue_t reaper;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ reaper = dispatch_queue_create("whozmove.reaper", DISPATCH_QUEUE_SERIAL); });
    dispatch_source_t source = dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC, carrier, DISPATCH_PROC_EXIT, reaper);
    __block BOOL reaped = NO;
    void (^reap)(void) = ^{
        if (reaped || waitpid(carrier, NULL, WNOHANG) != carrier) return;
        reaped = YES;
        dispatch_source_cancel(source);
        StopLeftBehind(pid, carrier, started);
        if (ended) dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ended);
    };
    dispatch_source_set_event_handler(source, reap);
    dispatch_resume(source);
    dispatch_async(reaper, reap);
    return pid;
}

// Waits for a tool Spawn started to end, until `until`: its wait status, or -1 if it's still running then.
static int WaitUntil(pid_t pid, NSDate *until) {
    int status = 0;
    for (;;) {
        pid_t ended = waitpid(pid, &status, WNOHANG);
        if (ended == pid) return status;
        if (ended < 0 && errno != EINTR) return 0;  // already reaped: nothing left to wait for
        if (until.timeIntervalSinceNow <= 0) return -1;
        usleep(10000);
    }
}

// Stops a tool Spawn started, with everything it started, and waits for its carrier (Spawn): its wait status.
static int StopGroup(pid_t pid, pid_t carrier) {
    int status = 0;
    killpg(pid, SIGKILL);
    if (carrier != pid) kill(carrier, SIGKILL);
    while (waitpid(carrier, &status, 0) < 0 && errno == EINTR) {}
    return status;
}

// A tool's exit code as a shell gives it: 128 plus the signal for one that was stopped.
static int ExitCode(int status) {
    return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + (WIFSIGNALED(status) ? WTERMSIG(status) : 0);
}

// Runs a command-line tool: {status, out, err}, or nil if it couldn't start. It runs in a process group of its own, in
// a session apart from this app's (Spawn), in `directory` when given, with this app's environment, and nothing on its
// input. What it prints and its errors are read side by side, so neither pipe fills up and holds it. After 20s it's
// stopped, with everything it started: told first (SIGTERM), so git can take its lock off the checkout, then a second
// later made to (SIGKILL); and its output isn't waited for past then, should something it started keep that open.
// Blocking; call off the main thread.
NSDictionary *RunTool(NSString *path, NSArray<NSString *> *arguments, NSString *directory) {
    return RunToolWithin(path, arguments, directory, nil, 20);
}

// The same, stopped after `seconds` (`timedOut` in what it gives says so), with `environment` in place of this app's
// when given.
NSDictionary *RunToolWithin(NSString *path, NSArray<NSString *> *arguments, NSString *directory,
                            NSDictionary<NSString *, NSString *> *environment, NSTimeInterval seconds) {
    // With no files left to open, a pipe can't be made, and what the tool says would go nowhere and read as nothing
    // (a checkout with no changes, say), so it isn't run.
    int output[2], errors[2];
    if (pipe(output) != 0) return nil;
    if (pipe(errors) != 0) {
        close(output[0]);
        close(output[1]);
        return nil;
    }
    // As for RunConversation: nothing else this app starts meanwhile holds these open; the tool gets its own copies.
    for (int fd = 0; fd < 2; fd++) {
        fcntl(output[fd], F_SETFD, FD_CLOEXEC);
        fcntl(errors[fd], F_SETFD, FD_CLOEXEC);
    }
    posix_spawn_file_actions_t files;
    posix_spawn_file_actions_init(&files);
    posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0);
    posix_spawn_file_actions_adddup2(&files, output[1], 1);
    posix_spawn_file_actions_adddup2(&files, errors[1], 2);
    // The _np form, for the reason RunConversationOn gives.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    if (directory) posix_spawn_file_actions_addchdir_np(&files, directory.fileSystemRepresentation);
#pragma clang diagnostic pop
    pid_t pid = 0, carrier = 0;
    int started = Spawn(&pid, &carrier, path, arguments, environment, &files, NO, NO);
    posix_spawn_file_actions_destroy(&files);
    close(output[1]);
    close(errors[1]);
    if (started != 0) {
        close(output[0]);
        close(errors[0]);
        return nil;
    }
    long long programStart = ProcessStartedAt(pid);
    NSMutableData *out = [NSMutableData data], *err = [NSMutableData data];
    BOOL outOpen = YES, errOpen = YES, timedOut = NO;
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    char buffer[16384];
    while (outOpen || errOpen) {
        // The limit holds even while it never stops writing, when poll never has to wait.
        if (deadline.timeIntervalSinceNow <= 0) {
            timedOut = YES;
            break;
        }
        struct pollfd ready[2] = {{outOpen ? output[0] : -1, POLLIN, 0}, {errOpen ? errors[0] : -1, POLLIN, 0}};
        int waited = poll(ready, 2, (int)MAX(0, deadline.timeIntervalSinceNow * 1000));
        if (waited < 0 && errno == EINTR) continue;
        if (waited == 0) timedOut = YES;
        if (waited <= 0) break;
        for (int i = 0; i < 2; i++) {
            if (!ready[i].revents) continue;
            ssize_t got = read(ready[i].fd, buffer, sizeof buffer);
            if (got < 0 && errno == EINTR) continue;
            if (got <= 0) {
                if (i == 0) outOpen = NO;
                else errOpen = NO;
                continue;
            }
            [i == 0 ? out : err appendBytes:buffer length:(NSUInteger)got];
        }
    }
    close(output[0]);
    close(errors[0]);
    int status = timedOut ? -1 : WaitUntil(carrier, deadline);
    if (status == -1) {
        timedOut = YES;
        killpg(pid, SIGTERM);
        status = WaitUntil(carrier, [NSDate dateWithTimeIntervalSinceNow:1]);
    }
    if (status == -1) status = StopGroup(pid, carrier);
    StopLeftBehind(pid, carrier, programStart);
    return @{@"status": @(ExitCode(status)), @"out": out, @"timedOut": @(timedOut),
             @"err": [[NSString alloc] initWithData:err encoding:NSUTF8StringEncoding] ?: @""};
}

// Runs a command-line tool and waits for it, for `seconds` at most: {status, out, timedOut, clipped}, or nil if it
// couldn't start. Its output is kept up to `cap` bytes, the last of them (where a failing tool says why), starting on a
// whole character; with `errors` its error output joins it, else that goes nowhere. It runs in a session apart from
// this app's (Spawn), so a login shell can't take over the terminal this app was started from, and one that runs too
// long is stopped along with everything it started. `environment` replaces this app's when given. Blocking; call off
// the main thread.
NSDictionary *RunBriefly(NSString *path, NSArray<NSString *> *arguments, NSDictionary<NSString *, NSString *> *environment,
                         NSTimeInterval seconds, NSUInteger cap, BOOL errors) {
    int output[2];
    if (pipe(output) != 0) return nil;
    posix_spawn_file_actions_t files;
    posix_spawn_file_actions_init(&files);
    posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0);
    posix_spawn_file_actions_adddup2(&files, output[1], 1);
    if (errors) posix_spawn_file_actions_adddup2(&files, output[1], 2);
    else posix_spawn_file_actions_addopen(&files, 2, "/dev/null", O_WRONLY, 0);
    pid_t pid = 0, carrier = 0;
    int started = Spawn(&pid, &carrier, path, arguments, environment, &files, NO, NO);
    posix_spawn_file_actions_destroy(&files);
    close(output[1]);
    if (started != 0) {
        close(output[0]);
        return nil;
    }
    long long programStart = ProcessStartedAt(pid);
    NSMutableData *out = [NSMutableData data];
    BOOL timedOut = NO, clipped = NO;
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    char buffer[16384];
    for (;;) {
        struct pollfd ready = {output[0], POLLIN, 0};
        int waited = poll(&ready, 1, (int)MAX(0, deadline.timeIntervalSinceNow * 1000));
        if (waited < 0 && errno == EINTR) continue;
        if (waited == 0) timedOut = YES;
        if (waited <= 0) break;
        ssize_t got = read(output[0], buffer, sizeof buffer);
        if (got < 0 && errno == EINTR) continue;
        if (got <= 0) break;  // its output closed: it has ended, or is about to
        [out appendBytes:buffer length:(NSUInteger)got];
        if (out.length > cap) {
            [out replaceBytesInRange:NSMakeRange(0, out.length - cap) withBytes:NULL length:0];
            clipped = YES;
        }
    }
    close(output[0]);
    // Cut part-way through a character, what's kept wouldn't read as text at all: it starts at the next whole one.
    if (clipped) {
        const uint8_t *bytes = out.bytes;
        NSUInteger skip = 0;
        while (skip < out.length && skip < 3 && (bytes[skip] & 0xC0) == 0x80) skip++;
        [out replaceBytesInRange:NSMakeRange(0, skip) withBytes:NULL length:0];
    }
    // Its output can close before it ends (or something it started can hold the output open), so the wait for it
    // to end keeps to the same time.
    int status = timedOut ? -1 : WaitUntil(carrier, deadline);
    if (status == -1) {
        timedOut = YES;
        status = StopGroup(pid, carrier);
    }
    StopLeftBehind(pid, carrier, programStart);
    return @{@"status": @(ExitCode(status)), @"out": out, @"timedOut": @(timedOut), @"clipped": @(clipped)};
}

// Runs a command-line tool that answers requests on its input, one line each, and stops it once it has answered:
// {status, answered, timedOut}, or nil if it couldn't start. `send` goes to its input; each line of its output goes to
// `line` until that says it's the answer (YES), for `seconds` at most. Then its input closes, which is how it's told to
// finish, and it gets 3 seconds to end on its own (tidying up after itself, as Claude Code removes its session file),
// then SIGTERM, then a second later SIGKILL, each to everything it started. It runs in a process group of its own, in a
// session apart from this app's (Spawn), in `folder`; `told`, when given, gets its pid as it starts, before anything is
// sent to it, so the caller can know it for its own while it runs. Blocking; call off the main thread.
NSDictionary *RunConversation(NSString *path, NSArray<NSString *> *arguments,
                              NSDictionary<NSString *, NSString *> *environment, NSString *folder, NSData *send,
                              BOOL (^line)(NSData *line), NSTimeInterval seconds, void (^told)(pid_t pid)) {
    return RunConversationOn(path, arguments, environment, folder, send, line, seconds, told, nil);
}

// As RunConversation, but kept for more: after each answer `next` is asked for what to send it now, and may wait for
// it as long as it likes (the tool waits too). What it gives goes to the tool's input, and its answer is read the same
// way, with `seconds` again; nil closes its input as RunConversation does. `answered` and `timedOut` are the last
// request's.
NSDictionary *RunConversationOn(NSString *path, NSArray<NSString *> *arguments,
                                NSDictionary<NSString *, NSString *> *environment, NSString *folder, NSData *send,
                                BOOL (^line)(NSData *line), NSTimeInterval seconds, void (^told)(pid_t pid),
                                NSData *(^next)(void)) {
    int input[2], output[2];
    if (pipe(input) != 0) return nil;
    if (pipe(output) != 0) {
        close(input[0]);
        close(input[1]);
        return nil;
    }
    // Every end is closed on exec, so nothing else this app starts meanwhile (a deploy) holds them open; the tool gets
    // its own copies. And a tool that has already ended makes writing to it fail rather than end this app (SIGPIPE).
    for (int fd = 0; fd < 2; fd++) {
        fcntl(input[fd], F_SETFD, FD_CLOEXEC);
        fcntl(output[fd], F_SETFD, FD_CLOEXEC);
    }
    fcntl(input[1], F_SETNOSIGPIPE, 1);
    posix_spawn_file_actions_t files;
    posix_spawn_file_actions_init(&files);
    posix_spawn_file_actions_adddup2(&files, input[0], 0);
    posix_spawn_file_actions_adddup2(&files, output[1], 1);
    posix_spawn_file_actions_addopen(&files, 2, "/dev/null", O_WRONLY, 0);
    // The _np form is the one every SDK has: macOS 26's names its replacement (and calls this one deprecated), which
    // older SDKs, CI's among them, don't have.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    if (folder) posix_spawn_file_actions_addchdir_np(&files, folder.fileSystemRepresentation);
#pragma clang diagnostic pop
    pid_t pid = 0, carrier = 0;
    int started = Spawn(&pid, &carrier, path, arguments, environment, &files, NO, NO);
    posix_spawn_file_actions_destroy(&files);
    close(input[0]);
    close(output[1]);
    if (started != 0) {
        close(input[1]);
        close(output[0]);
        return nil;
    }
    long long programStart = ProcessStartedAt(pid);
    if (told) told(pid);
    int toIt = input[1];
    void (^writeAll)(NSData *) = ^(NSData *data) {
        const uint8_t *bytes = data.bytes;
        for (NSUInteger sent = 0; sent < data.length;) {
            ssize_t wrote = write(toIt, bytes + sent, data.length - sent);
            if (wrote < 0 && errno == EINTR) continue;
            if (wrote <= 0) break;  // it has ended: what it said, if anything, is read below
            sent += (NSUInteger)wrote;
        }
    };
    writeAll(send);
    NSMutableData *pending = [NSMutableData data];
    BOOL answered = NO, timedOut = NO, ended = NO;
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    char buffer[16384];
    for (;;) {
        // Once it has answered, the next request, if there is one: sent, and read for as the first was.
        if (answered) {
            NSData *more = next ? next() : nil;
            if (!more) break;
            writeAll(more);
            answered = NO;
            deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
        }
        struct pollfd ready = {output[0], POLLIN, 0};
        int waited = poll(&ready, 1, (int)MAX(0, deadline.timeIntervalSinceNow * 1000));
        if (waited < 0 && errno == EINTR) continue;
        if (waited == 0) timedOut = YES;
        if (waited <= 0) break;
        ssize_t got = read(output[0], buffer, sizeof buffer);
        if (got < 0 && errno == EINTR) continue;
        if (got <= 0) {
            ended = YES;
            break;
        }
        [pending appendBytes:buffer length:(NSUInteger)got];
        for (;;) {
            const void *newline = memchr(pending.bytes, '\n', pending.length);
            if (!newline) break;
            NSUInteger length = (NSUInteger)((const char *)newline - (const char *)pending.bytes);
            NSData *each = [pending subdataWithRange:NSMakeRange(0, length)];
            [pending replaceBytesInRange:NSMakeRange(0, length + 1) withBytes:NULL length:0];
            if (each.length && line(each)) {
                answered = YES;
                break;
            }
        }
        if (pending.length > 8 * 1024 * 1024) pending.length = 0;  // no answer is that long; don't keep it growing
    }
    close(input[1]);
    // While it finishes, what it still says is read and dropped, so a full pipe can't keep it from ending.
    NSDate *grace = [NSDate dateWithTimeIntervalSinceNow:3];
    while (!ended && grace.timeIntervalSinceNow > 0) {
        struct pollfd ready = {output[0], POLLIN, 0};
        int waited = poll(&ready, 1, (int)MAX(0, grace.timeIntervalSinceNow * 1000));
        if (waited < 0 && errno == EINTR) continue;
        if (waited <= 0) break;
        ssize_t got = read(output[0], buffer, sizeof buffer);
        if (got < 0 && errno == EINTR) continue;
        if (got <= 0) ended = YES;
    }
    close(output[0]);
    int status = WaitUntil(carrier, grace);
    if (status == -1) {
        killpg(pid, SIGTERM);
        status = WaitUntil(carrier, [NSDate dateWithTimeIntervalSinceNow:1]);
    }
    if (status == -1) status = StopGroup(pid, carrier);
    StopLeftBehind(pid, carrier, programStart);
    return @{@"status": @(ExitCode(status)), @"answered": @(answered), @"timedOut": @(timedOut)};
}

// Runs a command-line tool that reads all of its input and reports as it goes: {status, timedOut}, or nil if it
// couldn't start. Its input is written and its output read at the same time, so a long input and a long report can't
// each fill their pipe and wait on the other. `more` gives the next piece of its input until there's none left (nil),
// when its input closes; each line of its output goes to `line`, the last one too if it has no line break. After
// `seconds` it's stopped, with everything it started. It runs in a process group of its own, in a session apart from
// this app's (Spawn), with its output's errors dropped, and in macOS's background band with `background`; with
// `keepsGrants`, with the permissions you gave Whozmove, for a tool that reads your files itself on Whozmove's behalf
// (Spawn). Blocking; call off the main thread.
NSDictionary *RunFeeding(NSString *path, NSArray<NSString *> *arguments, NSDictionary<NSString *, NSString *> *environment,
                         NSData *(^more)(void), void (^line)(NSData *line), NSTimeInterval seconds, BOOL background,
                         BOOL keepsGrants) {
    int input[2], output[2];
    if (pipe(input) != 0) return nil;
    if (pipe(output) != 0) {
        close(input[0]);
        close(input[1]);
        return nil;
    }
    // As for RunConversation: nothing else this app starts holds these open, and writing to a tool that has ended
    // fails rather than ending this app. Its input is written only as fast as it takes it.
    for (int fd = 0; fd < 2; fd++) {
        fcntl(input[fd], F_SETFD, FD_CLOEXEC);
        fcntl(output[fd], F_SETFD, FD_CLOEXEC);
    }
    fcntl(input[1], F_SETNOSIGPIPE, 1);
    fcntl(input[1], F_SETFL, O_NONBLOCK);
    posix_spawn_file_actions_t files;
    posix_spawn_file_actions_init(&files);
    posix_spawn_file_actions_adddup2(&files, input[0], 0);
    posix_spawn_file_actions_adddup2(&files, output[1], 1);
    posix_spawn_file_actions_addopen(&files, 2, "/dev/null", O_WRONLY, 0);
    pid_t pid = 0, carrier = 0;
    int started = Spawn(&pid, &carrier, path, arguments, environment, &files, background, keepsGrants);
    posix_spawn_file_actions_destroy(&files);
    close(input[0]);
    close(output[1]);
    if (started != 0) {
        close(input[1]);
        close(output[0]);
        return nil;
    }
    long long programStart = ProcessStartedAt(pid);
    NSData *piece = more();
    NSUInteger at = 0;
    BOOL feeding = piece != nil, timedOut = NO;
    if (!feeding) close(input[1]);
    NSMutableData *pending = [NSMutableData data];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    char buffer[16384];
    for (;;) {
        // Each round lets go of what it made (the pieces fed, the lines read), however long the run is.
        @autoreleasepool {
            // The limit holds even while it never stops writing, when poll never has to wait.
            if (deadline.timeIntervalSinceNow <= 0) {
                timedOut = YES;
                break;
            }
            struct pollfd ready[2] = {{output[0], POLLIN, 0}, {feeding ? input[1] : -1, POLLOUT, 0}};
            int waited = poll(ready, 2, (int)MAX(0, deadline.timeIntervalSinceNow * 1000));
            if (waited < 0 && errno == EINTR) continue;
            if (waited == 0) timedOut = YES;
            if (waited <= 0) break;
            if (feeding && ready[1].revents) {
                ssize_t wrote = piece.length > at
                    ? write(input[1], (const char *)piece.bytes + at, piece.length - at) : 0;
                if (wrote < 0 && (errno == EAGAIN || errno == EINTR)) wrote = 0;
                if (wrote < 0) feeding = NO;  // it has stopped reading: what it says is still read below
                else at += (NSUInteger)wrote;
                while (feeding && at >= piece.length) {
                    piece = more();
                    at = 0;
                    if (!piece) feeding = NO;
                }
                if (!feeding) close(input[1]);
            }
            if (!ready[0].revents) continue;
            ssize_t got = read(output[0], buffer, sizeof buffer);
            if (got < 0 && errno == EINTR) continue;
            if (got <= 0) break;
            [pending appendBytes:buffer length:(NSUInteger)got];
            for (;;) {
                const void *newline = memchr(pending.bytes, '\n', pending.length);
                if (!newline) break;
                NSUInteger length = (NSUInteger)((const char *)newline - (const char *)pending.bytes);
                if (length) line([pending subdataWithRange:NSMakeRange(0, length)]);
                [pending replaceBytesInRange:NSMakeRange(0, length + 1) withBytes:NULL length:0];
            }
        }
    }
    if (feeding) close(input[1]);
    if (pending.length && !timedOut) line(pending);
    close(output[0]);
    int status = timedOut ? -1 : WaitUntil(carrier, [NSDate dateWithTimeIntervalSinceNow:3]);
    if (status == -1) status = StopGroup(pid, carrier);
    StopLeftBehind(pid, carrier, programStart);
    return @{@"status": @(ExitCode(status)), @"timedOut": @(timedOut)};
}

// Your shell, as your terminal starts it, when it's one that takes the scripts Whozmove gives it (zsh or bash); else
// zsh. What you set up for your terminal (the PATH, version managers) is set up there.
NSString *LoginShell(void) {
    struct passwd *account = getpwuid(getuid());
    NSString *shell = account && account->pw_shell
        ? [NSFileManager.defaultManager stringWithFileSystemRepresentation:account->pw_shell
                                                                    length:strlen(account->pw_shell)] : nil;
    BOOL takesScript = [@[@"zsh", @"bash"] containsObject:shell.lastPathComponent ?: @""];
    return takesScript && [NSFileManager.defaultManager isExecutableFileAtPath:shell] ? shell : @"/bin/zsh";
}

// The PATH your terminal has, as your login shell sets it up: the app starts from launchd with only the system's own
// folders, where a tool installed with Homebrew or a version manager isn't found. Kept once the shell has said; a shell
// that didn't (too slow, as just after logging in) is asked again five minutes later, and meanwhile the app's own PATH
// with Homebrew's folders added stands in. Blocking; call off the main thread.
NSString *LoginPath(void) {
    static NSString *found;
    static NSTimeInterval failedAt;
    static NSLock *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSLock new]; });
    [lock lock];
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    if (!found && now - failedAt >= 300) {
        NSDictionary *run = RunBriefly(LoginShell(), @[@"-l", @"-i", @"-c", @"printf '\\n__whozmove_path__%s\\n' \"$PATH\""],
                                       nil, 5, 64 * 1024, NO);
        // Looked for in the bytes, so something a startup file prints that isn't UTF-8 can't hide it.
        NSData *out = run[@"out"], *mark = [@"\n__whozmove_path__" dataUsingEncoding:NSUTF8StringEncoding];
        NSRange at = out.length ? [out rangeOfData:mark options:NSDataSearchBackwards range:NSMakeRange(0, out.length)]
                                : NSMakeRange(NSNotFound, 0);
        if (at.location != NSNotFound) {
            NSData *rest = [out subdataWithRange:NSMakeRange(NSMaxRange(at), out.length - NSMaxRange(at))];
            NSString *line = [[[NSString alloc] initWithData:rest encoding:NSUTF8StringEncoding]
                              componentsSeparatedByString:@"\n"].firstObject;
            if (line.length) found = line;
        }
        if (!found) failedAt = now;
    }
    NSString *path = found;
    [lock unlock];
    if (path) return path;
    NSString *own = NSProcessInfo.processInfo.environment[@"PATH"] ?: @"/usr/bin:/bin:/usr/sbin:/sbin";
    return [own stringByAppendingString:@":/opt/homebrew/bin:/usr/local/bin"];
}

// What xcode-select's answer comes to: it couldn't be asked (the run never started, said nothing in time, as on a
// busy Mac or the first time Whozmove Helper starts, or ended without answering: stopped by a signal, 128 and up, or
// the helper's 127 when it lost track of it), it says there are no developer tools (its own exit, 2, or a folder with
// no git), or it names a git. Telling the first from the second is what lets a look that couldn't ask try again soon
// (DeveloperToolsAskAgainAfter) instead of taking its silence for "none installed".
ToolsAnswer DeveloperToolsAnswerFrom(NSDictionary *run, NSString **git) {
    if (git) *git = nil;
    int status = [run[@"status"] intValue];
    if (!run || [run[@"timedOut"] boolValue] || status == 127 || status >= 128) return ToolsAnswerNotAsked;
    if (status != 0) return ToolsAnswerNone;
    NSString *folder = [[[NSString alloc] initWithData:run[@"out"] encoding:NSUTF8StringEncoding]
                        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!folder.isAbsolutePath) return ToolsAnswerNone;
    NSString *found = [folder stringByAppendingPathComponent:@"usr/bin/git"];
    if (![NSFileManager.defaultManager isExecutableFileAtPath:found]) return ToolsAnswerNone;
    if (git) *git = found;
    return ToolsAnswerFound;
}

// How long an answer from xcode-select holds before it's asked again, and how soon to ask again after a look that
// couldn't ask. One that couldn't is most likely a busy Mac or a helper starting up slowly, so asking again soon finds
// tools that are there; doubling the wait for each one in a row keeps a helper that never answers from filling the log
// every few seconds.
static const NSTimeInterval kToolsAnswerHolds = 5 * 60;
static const NSTimeInterval kToolsRetryFirst = 10;

NSTimeInterval DeveloperToolsAskAgainAfter(NSInteger failures) {
    if (failures <= 0) return kToolsAnswerHolds;
    NSTimeInterval wait = kToolsRetryFirst;
    for (NSInteger i = 1; i < failures && wait < kToolsAnswerHolds; i++) wait *= 2;
    return MIN(wait, kToolsAnswerHolds);
}

// Whether xcode-select is asked again now: never asked (or asked to look now, `askedAt` 0), or its wait has passed.
BOOL DeveloperToolsAskDue(NSTimeInterval askedAt, NSTimeInterval now, NSInteger failures) {
    return !askedAt || now - askedAt >= DeveloperToolsAskAgainAfter(failures);
}

// How many asks in a row couldn't ask xcode-select, after one that came to `answer`: one more, or none once answered.
NSInteger DeveloperToolsFailuresAfter(NSInteger failures, ToolsAnswer answer) {
    return answer == ToolsAnswerNotAsked ? failures + 1 : 0;
}

// The git in the folder xcode-select names (Apple's command line developer tools, or Xcode), or how it came to none
// (DeveloperToolsAnswerFrom). xcode-select isn't one of the stand-ins in /usr/bin that run a developer tool, so asking
// it never sets off macOS's offer to install them.
static ToolsAnswer DeveloperGit(NSString **git) {
    ToolsAnswer answer = DeveloperToolsAnswerFrom(RunBriefly(@"/usr/bin/xcode-select", @[@"-p"], nil, 5, 4096, NO), git);
    if (answer != ToolsAnswerFound) return answer;
    NSDictionary *version = RunBriefly(*git, @[@"--version"], nil, 5, 4096, NO);
    // Not run, or not in time, it's asked again soon; one that runs and fails is no git to use, so Install is offered.
    if (!version || [version[@"timedOut"] boolValue] || [version[@"status"] intValue] != 0) {
        *git = nil;
        return !version || [version[@"timedOut"] boolValue] ? ToolsAnswerNotAsked : ToolsAnswerNone;
    }
    NSString *said = [[[NSString alloc] initWithData:version[@"out"] encoding:NSUTF8StringEncoding]
                      stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (GitVersionReads(said)) return answer;
    LogProblem([NSString stringWithFormat:@"%@ is too old for Whozmove (%@): update Apple's developer tools", *git, said]);
    *git = nil;
    return ToolsAnswerTooOld;
}

// What DeveloperToolsGit keeps: the git found, while it's there; when xcode-select was last asked, by the Mac's uptime
// (0: never, or ask now); how many asks in a row couldn't ask xcode-select, which says when to ask next
// (DeveloperToolsAskAgainAfter); what the last ask came to (DeveloperToolsState); whether an ask is under way, and
// whether one has finished yet, whatever it came to. Changed only under the guard.
static NSString *toolsGit;
static NSTimeInterval toolsAskedAt;
static NSInteger toolsFailures;
static ToolsAnswer toolsLast = ToolsAnswerNotAsked;
static BOOL toolsAsking, toolsAnswered;
static NSObject *toolsGuard;
static dispatch_queue_t toolsQueue;

static void ToolsSetUp(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        toolsGuard = [NSObject new];
        toolsQueue = dispatch_queue_create("whozmove.developer-tools", DISPATCH_QUEUE_SERIAL);
    });
}

// The git in Apple's command line developer tools, or Xcode, once they're installed, else nil. Until they are,
// /usr/bin/git (and the other stand-ins there) offers to install them each time it's run, so Whozmove runs no git of
// its own before this names one: git itself runs from here (GitRead), never through the stand-in, and gh, which runs
// git, a new worktree's git and the claude asked about your plan's usage, which may run it, wait for it too
// (DeveloperToolsReady). The git found is checked on every call, which starts nothing, so tools taken away while
// Whozmove runs are noticed at once. Until they're there, it asks xcode-select again at most every 5 minutes, or
// within seconds, then less often, after an ask that couldn't reach it (DeveloperToolsAskAgainAfter), timed by the
// Mac's uptime, which is never set back, one ask at a time, on a queue of its own (DeveloperToolsLookNow asks
// sooner). Every call waits for the first ask to finish, wherever it's made, and whatever it came to; after that, a
// call off the main thread waits for an ask under way, and one on it never waits, so a retry never holds one up.
NSString *DeveloperToolsGit(void) {
    ToolsSetUp();
    @synchronized (toolsGuard) {
        if (toolsGit && access(toolsGit.fileSystemRepresentation, X_OK) != 0) {
            toolsGit = nil;
            toolsAskedAt = 0;
        }
        NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
        if (!toolsGit && !toolsAsking && DeveloperToolsAskDue(toolsAskedAt, now, toolsFailures)) {
            toolsAskedAt = now;
            toolsAsking = YES;
            // Set going while the guard is held, so a call that waits for the answer is queued behind it.
            dispatch_async(toolsQueue, ^{
                NSString *found = nil;
                ToolsAnswer answer = DeveloperGit(&found);
                @synchronized (toolsGuard) {
                    toolsGit = found;
                    toolsFailures = DeveloperToolsFailuresAfter(toolsFailures, answer);
                    toolsLast = answer;
                    toolsAsking = NO;
                    toolsAnswered = YES;
                }
            });
        }
        if (!toolsAsking || (toolsAnswered && NSThread.isMainThread)) return toolsGit;
    }
    dispatch_sync(toolsQueue, ^{});
    @synchronized (toolsGuard) {
        return toolsGit;
    }
}

// Whether Apple's command line developer tools, or Xcode, are installed (DeveloperToolsGit).
BOOL DeveloperToolsReady(void) {
    return DeveloperToolsGit() != nil;
}

// How they stand, for what says so to you: found; none, as xcode-select said; or not known yet, while no ask has
// reached xcode-select since they were last found, which asks again within seconds (DeveloperToolsAskAgainAfter). So
// a Mac that has them is never told to install them because macOS couldn't be asked.
ToolsAnswer DeveloperToolsState(void) {
    DeveloperToolsGit();
    @synchronized (toolsGuard) {
        if (toolsGit) return ToolsAnswerFound;
        return toolsLast == ToolsAnswerNone || toolsLast == ToolsAnswerTooOld ? toolsLast : ToolsAnswerNotAsked;
    }
}

// The same, asked of xcode-select again now rather than once its wait (DeveloperToolsAskAgainAfter) has passed, while
// macOS's installer puts them in (the install module, every 10 seconds then); everything else hears the answer too.
// Off the main thread, as it waits for it.
ToolsAnswer DeveloperToolsLookNow(void) {
    ToolsSetUp();
    @synchronized (toolsGuard) {
        if (!toolsGit && !toolsAsking) toolsAskedAt = 0;
    }
    return DeveloperToolsState();
}

// Runs a command from a checkout: in your shell (LoginShell) with your terminal's PATH (LoginPath), but without your
// shell's startup files, which a command the panel runs shouldn't wait on; and as yours, not
// an agent's, so the marks agents put on their commands (`marks`, the core's agentMarks) are taken off. With `errors`,
// its error output joins what it prints. Blocking. Nil, and nothing runs, until the marks are known: what an agent left
// on the panel's environment must never reach the command.
NSDictionary *RunInCheckout(NSString *command, NSString *folder, NSTimeInterval seconds, BOOL errors,
                            NSArray<NSString *> *marks) {
    if (!marks) return nil;
    NSString *shell = LoginShell();
    NSArray *noStartupFiles = [shell.lastPathComponent isEqual:@"bash"] ? @[@"--noprofile", @"--norc"] : @[@"-f"];
    NSString *unset = marks.count ? [NSString stringWithFormat:@"unset %@; ", [marks componentsJoinedByString:@" "]]
                                  : @"";
    NSString *script = [unset stringByAppendingString:@"cd -- \"$1\" && eval \"$2\""];
    NSMutableDictionary *environment = [NSProcessInfo.processInfo.environment mutableCopy];
    [environment removeObjectsForKeys:marks ?: @[]];
    environment[@"PATH"] = LoginPath();
    NSMutableArray *arguments = [noStartupFiles mutableCopy];
    [arguments addObjectsFromArray:@[@"-c", script, shell.lastPathComponent, folder, command]];
    return RunBriefly(shell, arguments, environment, seconds, 64 * 1024, errors);
}
