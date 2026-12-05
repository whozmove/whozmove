// ProcessWatch: tells when a process ends, or is paused or carried on, from the kernel.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "ProcessWatch.h"
#import "Processes.h"

// Each watcher's processes; a kernel source for each process watched now, by pid, and whether each was paused when last
// looked at; the processes asked for that had already ended, so each is counted once; and the count.
static NSMutableDictionary<NSString *, NSSet<NSNumber *> *> *asked;
static NSMutableDictionary<NSNumber *, dispatch_source_t> *sources;
static NSMutableDictionary<NSNumber *, NSNumber *> *paused;
static NSMutableSet<NSNumber *> *ended;
static NSUInteger events;

// The kernel tells every signal a process is sent, and not which: a session gets one each time a command it ran ends,
// or its terminal is resized. Only a pause or a carry-on is counted, by whether it's stopped now, looked at again a
// moment later in case the signal is told before it has taken.
static void Signalled(NSNumber *pid, BOOL again) {
    if (!sources[pid]) return;
    BOOL stopped = ProcessStopped(pid.intValue);
    if (stopped != [paused[pid] boolValue]) {
        paused[pid] = @(stopped);
        events++;
    } else if (!again) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 5), dispatch_get_main_queue(), ^{
            Signalled(pid, YES);
        });
    }
}

// A process watched has ended: counted once, and its source let go.
static void Ended(NSNumber *pid) {
    dispatch_source_t source = sources[pid];
    if (source) dispatch_source_cancel(source);
    [sources removeObjectForKey:pid];
    [paused removeObjectForKey:pid];
    if ([ended containsObject:pid]) return;
    [ended addObject:pid];
    events++;
}

void WatchProcesses(NSString *watcher, NSSet<NSNumber *> *pids) {
    if (!asked) {
        asked = [NSMutableDictionary dictionary];
        sources = [NSMutableDictionary dictionary];
        paused = [NSMutableDictionary dictionary];
        ended = [NSMutableSet set];
    }
    asked[watcher] = pids ?: [NSSet set];
    NSMutableSet<NSNumber *> *all = [NSMutableSet set];
    for (NSSet<NSNumber *> *each in asked.allValues) [all unionSet:each];
    for (NSNumber *pid in sources.allKeys)
        if (![all containsObject:pid]) {
            dispatch_source_cancel(sources[pid]);
            [sources removeObjectForKey:pid];
            [paused removeObjectForKey:pid];
        }
    [ended intersectSet:all];
    for (NSNumber *pid in all) {
        if (sources[pid] || [ended containsObject:pid] || pid.intValue <= 0) continue;
        if (!ProcessAlive(pid.intValue)) {
            Ended(pid);
            continue;
        }
        dispatch_source_t source = dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC, pid.intValue,
                                                          DISPATCH_PROC_EXIT | DISPATCH_PROC_SIGNAL,
                                                          dispatch_get_main_queue());
        if (!source) continue;
        sources[pid] = source;
        paused[pid] = @(ProcessStopped(pid.intValue));
        dispatch_source_set_event_handler(source, ^{
            if (sources[pid] != source) return;
            if (dispatch_source_get_data(source) & DISPATCH_PROC_EXIT) Ended(pid);
            else Signalled(pid, NO);
        });
        dispatch_resume(source);
        // One that ended as its source was being set up is told by the kernel as it's added; looked at again here too,
        // so it's never missed.
        if (!ProcessAlive(pid.intValue)) Ended(pid);
    }
}

NSUInteger ProcessEvents(void) {
    return events;
}
