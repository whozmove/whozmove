// LFSPointers: what Git LFS keeps in git in place of a file, worked out by Whozmove itself (LFSPointers.h).
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "LFSPointers.h"
#import "Text.h"
#import <CommonCrypto/CommonDigest.h>

NSString *const kLFSFilter = @"lfs";
NSString *const kLFSPointersFlag = @"--helper-lfs-pointers";

static const NSUInteger kPointerUnder = 1024;
// The most a packet carries, as git's own protocol sets it.
static const NSUInteger kPacketMost = 65516;

NSString *LFSPointersCommand(void) {
    return [NSString stringWithFormat:@"%@ %@", ShellWord(NSBundle.mainBundle.executablePath), kLFSPointersFlag];
}

NSData *LFSPointerFor(NSData *head, unsigned long long size, NSData *sha256) {
    if (size == 0) return NSData.data;
    if (size < kPointerUnder) {
        NSString *text = [[NSString alloc] initWithData:head encoding:NSUTF8StringEncoding];
        if ([text hasPrefix:@"version https://git-lfs.github.com/spec/v1\n"] && [text containsString:@"\noid sha256:"]
            && [text containsString:@"\nsize "]) return head;
    }
    NSMutableString *hex = [NSMutableString string];
    for (NSUInteger i = 0; i < sha256.length; i++) [hex appendFormat:@"%02x", ((const uint8_t *)sha256.bytes)[i]];
    return [[NSString stringWithFormat:@"version https://git-lfs.github.com/spec/v1\noid sha256:%@\nsize %llu\n", hex,
                                       size] dataUsingEncoding:NSUTF8StringEncoding];
}

typedef NS_ENUM(NSInteger, Packet) { PacketText, PacketFlush, PacketEnd, PacketBad };

// One packet: four hex digits for its length, themselves counted, then what it carries; 0000 ends a list.
static Packet Read(FILE *in, char *into, NSUInteger *length) {
    char digits[5] = {0};
    size_t got = fread(digits, 1, 4, in);
    if (got == 0 && feof(in)) return PacketEnd;
    char *stop = NULL;
    unsigned long all = got == 4 ? strtoul(digits, &stop, 16) : 1;
    if (got != 4 || *stop || (all && all < 4) || all > kPacketMost + 4) return PacketBad;
    if (!all) return PacketFlush;
    *length = all - 4;
    return fread(into, 1, *length, in) == *length ? PacketText : PacketBad;
}

static void Say(FILE *out, NSData *data) {
    fprintf(out, "%04lx", (unsigned long)data.length + 4);
    fwrite(data.bytes, 1, data.length, out);
}

static void SayLine(FILE *out, const char *line) {
    fprintf(out, "%04lx%s\n", strlen(line) + 5, line);
}

static void Flush(FILE *out) {
    fputs("0000", out);
}

int LFSPointersRun(FILE *in, FILE *out) {
    char *packet = malloc(kPacketMost);
    NSUInteger length = 0;
    // A list of lines up to its end, kept in `lines` when given.
    Packet (^list)(NSMutableArray *) = ^Packet(NSMutableArray *lines) {
        NSUInteger count = 0;
        for (;; count++) {
            NSUInteger size = 0;
            Packet kind = Read(in, packet, &size);
            // The end of everything only between lists; within one, it was cut short.
            if (kind != PacketText) return kind == PacketEnd && count ? PacketBad : kind;
            NSString *line = [[NSString alloc] initWithBytes:packet length:size encoding:NSUTF8StringEncoding];
            [lines addObject:[line stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet] ?: @""];
        }
    };
    int status = 1;
    if (list(nil) != PacketFlush) goto done;
    SayLine(out, "git-filter-server");
    SayLine(out, "version=2");
    Flush(out);
    fflush(out);
    if (list(nil) != PacketFlush) goto done;
    SayLine(out, "capability=clean");
    Flush(out);
    fflush(out);
    for (;;) {
        @autoreleasepool {
            NSMutableArray<NSString *> *asked = [NSMutableArray array];
            Packet kind = list(asked);
            if (kind == PacketEnd) status = 0;
            if (kind != PacketFlush) break;
            CC_SHA256_CTX sum;
            CC_SHA256_Init(&sum);
            unsigned long long size = 0;
            NSMutableData *head = [NSMutableData data];
            while ((kind = Read(in, packet, &length)) == PacketText) {
                CC_SHA256_Update(&sum, packet, (CC_LONG)length);
                size += length;
                if (head.length < kPointerUnder) [head appendBytes:packet length:length];
            }
            if (kind != PacketFlush) break;
            if ([asked containsObject:@"command=clean"]) {
                NSMutableData *sha256 = [NSMutableData dataWithLength:CC_SHA256_DIGEST_LENGTH];
                CC_SHA256_Final(sha256.mutableBytes, &sum);
                NSData *pointer = LFSPointerFor(head, size, sha256);
                SayLine(out, "status=success");
                Flush(out);
                if (pointer.length) Say(out, pointer);
                Flush(out);
            } else SayLine(out, "status=error");
            // The status again, unchanged.
            Flush(out);
            fflush(out);
        }
    }
done:
    free(packet);
    return status;
}
