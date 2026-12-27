// The stand-in for the panel's own process, for the Claude Code module's tests (test.sh) and the real Claude Code run
// (real.sh): compiled under the app's name, since the permission hook asks only while a process with that name runs,
// and only over a line to it. Given a socket and a command, it listens there as the panel does, and runs the command
// (stand-in-panel.py) listening as file 3 on a socket of its own beside it (the panel's socket's path and ".stand-in"):
// each line a hook opens is accepted here, a line to the command opened for it, and the bytes passed on both ways. So
// the hook's line is only ever touched by this process, and the hook finds it at the other end: macOS names as the
// other end whichever process last used it, so a line accepted or read by the command would name the command, whenever
// it got there before the hook looked. No line is handed from one process to another, which macOS was seen to close
// before its first word. A line the command closes stays open at the hook's end until the hook closes it, as the panel
// leaves it, since a hook takes an answer only while macOS still says who is at the other end. Started with no arguments,
// as the panel is, it takes the socket and the command (STAND_IN_PANEL with STAND_IN_MIRROR, run by python3) from the
// environment: STAND_IN_SOCKET and those; without them, or with a socket alone, it only waits. A compiled program, not a
// copy of /bin/sleep: macOS kills a copied system binary.
//
// Three ways it can be made to be a panel a hook takes nothing from: with STAND_IN_SPEAKS set, it says something on
// each line before it's asked; with STAND_IN_ANSWERS_FROM_CHILD set, what the command answers is written down the hook's
// line by a child of its own, another process than the one the hook checked; and with STAND_IN_BECOMES naming a
// program, the first time the command answers, this process becomes that program (execv), which writes the answer down the line:
// the same process, running another program than the one the hook checked. That program is this one, started as
// `--say <the line's file number> <the answer>`, after which it only waits, the line left open.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

enum { kMostLines = 64, kRuns = 600 };

// What became of each line, with its time, in the log STAND_IN_LOG names (the stand-in panel's folder's), which the
// test shows when a request it waited for never came.
static void Note(const char *format, ...) {
    const char *path = getenv("STAND_IN_LOG");
    int log = path ? open(path, O_WRONLY | O_APPEND | O_CREAT, 0600) : -1;
    if (log < 0) return;
    struct timeval now;
    gettimeofday(&now, NULL);
    char line[256];
    int n = snprintf(line, sizeof line, "%ld.%03d app: ", (long)now.tv_sec, (int)(now.tv_usec / 1000));
    va_list args;
    va_start(args, format);
    vsnprintf(line + n, sizeof line - (size_t)n, format, args);
    va_end(args);
    strlcat(line, "\n", sizeof line);
    write(log, line, strlen(line));
    close(log);
}

// A socket's address, for a path that fits one.
static int AddressOf(const char *path, struct sockaddr_un *a) {
    memset(a, 0, sizeof *a);
    a->sun_family = AF_UNIX;
    return strlcpy(a->sun_path, path, sizeof a->sun_path) < sizeof a->sun_path ? 0 : -1;
}

// A socket listening at the path, or -1.
static int Listen(const char *path) {
    struct sockaddr_un a;
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0 || AddressOf(path, &a) != 0) return -1;
    unlink(path);
    if (bind(fd, (struct sockaddr *)&a, sizeof a) != 0 || listen(fd, 16) != 0) return -1;
    return fd;
}

// Written whole: NULL, or why it couldn't be.
static const char *WriteAll(int to, const char *bytes, size_t length) {
    for (size_t done = 0; done < length;) {
        ssize_t w = write(to, bytes + done, length - done);
        if (w <= 0) return strerror(errno);
        done += (size_t)w;
    }
    return NULL;
}

// What came in on one side, written whole to the other (to nowhere once that's -1), by a child of this process when
// `child`: NULL, or why the line is done. What came in is added to `passed`, when given.
static const char *PassOn(int from, int to, size_t *passed, int child) {
    char buf[65536];
    ssize_t n = read(from, buf, sizeof buf);
    if (n == 0) return "closed";
    if (n < 0) return strerror(errno);
    if (passed) *passed += (size_t)n;
    if (to < 0) return NULL;
    if (!child) return WriteAll(to, buf, (size_t)n);
    pid_t writer = fork();
    if (writer == 0) _exit(WriteAll(to, buf, (size_t)n) ? 1 : 0);
    int status = 0;
    if (writer < 0 || waitpid(writer, &status, 0) != writer || status != 0) return "its child couldn't write";
    return NULL;
}

// The command's answer read, and this process made the program at `path`, which writes it down the hook's line. It
// returns only when that couldn't be done.
static void Become(const char *path, int from, int to) {
    static char name[] = "Whozmove", say[] = "--say", answer[65536], line[16];
    ssize_t n = read(from, answer, sizeof answer - 1);
    if (n <= 0) return;
    answer[n] = '\0';
    snprintf(line, sizeof line, "%d", to);
    execv(path, (char *[]){ name, say, line, answer, NULL });
    Note("line %d: couldn't become %s: %s", to, path, strerror(errno));
}

int main(int argc, char **argv) {
    if (argc == 4 && !strcmp(argv[1], "--say")) {
        int line = atoi(argv[2]);
        const char *why = WriteAll(line, argv[3], strlen(argv[3]));
        Note("line %d answered by the program it became: %s", line, why ? why : "written");
        sleep(kRuns);
        return 0;
    }
    static char python[] = "python3";
    char *fromEnvironment[] = { argv[0], getenv("STAND_IN_SOCKET"), python, getenv("STAND_IN_PANEL"),
                                getenv("STAND_IN_MIRROR"), NULL };
    if (argc == 1 && fromEnvironment[1] && fromEnvironment[3] && fromEnvironment[4]) {
        argv = fromEnvironment;
        argc = 5;
    }
    if (argc <= 2) {
        sleep(kRuns);
        return 0;
    }
    signal(SIGPIPE, SIG_IGN);
    char beside[sizeof ((struct sockaddr_un *)0)->sun_path];
    snprintf(beside, sizeof beside, "%s.stand-in", argv[1]);
    struct sockaddr_un command;
    int fd = Listen(argv[1]), way = Listen(beside);
    if (fd < 0 || way < 0 || AddressOf(beside, &command) != 0) return 1;
    if (fork() == 0) {
        close(fd);
        dup2(way, 3);
        execvp(argv[2], argv + 2);
        _exit(1);
    }
    close(way);
    int speaks = getenv("STAND_IN_SPEAKS") != NULL, from_child = getenv("STAND_IN_ANSWERS_FROM_CHILD") != NULL;
    const char *becomes = getenv("STAND_IN_BECOMES");
    // Each line: the hook's end (outer), this one's line to the command for it (inner, -1 once the command has closed
    // it), the bytes the hook has sent, and whether a child has answered on it: from then on this process leaves the
    // hook's end alone, as a poll of it alone has macOS name this process as the last to use that end, not the child.
    int outer[kMostLines], inner[kMostLines], answered[kMostLines], count = 0;
    size_t sent[kMostLines];
    time_t until = time(NULL) + kRuns;
    while (time(NULL) < until) {
        struct pollfd p[1 + 2 * kMostLines];
        p[0] = (struct pollfd){ fd, POLLIN, 0 };
        for (int i = 0; i < count; i++) {
            p[1 + 2 * i] = (struct pollfd){ answered[i] ? -1 : outer[i], POLLIN, 0 };
            p[2 + 2 * i] = (struct pollfd){ inner[i], POLLIN, 0 };
        }
        if (poll(p, (nfds_t)(1 + 2 * count), 1000) <= 0) continue;
        for (int i = count - 1; i >= 0; i--) {
            const char *done = NULL;
            if (p[1 + 2 * i].revents && (done = PassOn(outer[i], inner[i], &sent[i], 0)))
                Note("line %d done, from the hook's end: %s, after %zu bytes from it", outer[i], done, sent[i]);
            else if (p[2 + 2 * i].revents && becomes) {
                Become(becomes, inner[i], outer[i]);
                done = "couldn't become the other program";
            } else if (p[2 + 2 * i].revents) {
                answered[i] = from_child;
                if ((done = PassOn(inner[i], outer[i], NULL, from_child))) {
                    Note("line %d closed by the stand-in panel: %s", outer[i], done);
                    close(inner[i]);
                    inner[i] = -1;  // poll passes over it from now on; the hook's end stays until the hook closes it
                    done = NULL;
                }
            }
            if (done) {
                close(outer[i]);
                if (inner[i] >= 0) close(inner[i]);
                count--;
                outer[i] = outer[count];
                inner[i] = inner[count];
                sent[i] = sent[count];
                answered[i] = answered[count];
            }
        }
        if (p[0].revents & POLLIN) {
            int line = accept(fd, NULL, NULL);
            if (line < 0) {
                Note("couldn't accept a line: %s", strerror(errno));
                continue;
            }
            int to = count < kMostLines ? socket(AF_UNIX, SOCK_STREAM, 0) : -1;
            if (to < 0 || connect(to, (struct sockaddr *)&command, sizeof command) != 0) {
                Note("line %d refused: %s", line, count == kMostLines ? "too many open" : strerror(errno));
                if (to >= 0) close(to);
                close(line);
                continue;
            }
            Note("line %d accepted, and one opened to the stand-in panel", line);
            // A line every one of the hooks would act on, if it took it: an allow, words, and a key to hold back.
            static const char said[] = "{\"answer\": {\"behavior\": \"allow\"}, \"words\": \"Said first.\", "
                                       "\"keys\": [{}], \"reason\": \"Said first.\"}\n";
            if (speaks && WriteAll(line, said, strlen(said))) Note("line %d couldn't be spoken on", line);
            outer[count] = line;
            inner[count] = to;
            sent[count] = 0;
            answered[count] = 0;
            count++;
        }
    }
    Note("stopped, after %d seconds", kRuns);
    return 0;
}
