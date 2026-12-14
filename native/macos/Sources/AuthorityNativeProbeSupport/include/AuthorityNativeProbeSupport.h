#ifndef AUTHORITY_NATIVE_PROBE_SUPPORT_H
#define AUTHORITY_NATIVE_PROBE_SUPPORT_H

#include <stdbool.h>
#include <stdint.h>

typedef struct {
    int32_t pid;
    uint32_t parent_pid;
    uint32_t uid;
    int32_t bsd_bytes;
    uint64_t start_sec;
    uint64_t start_usec;
    int64_t boot_sec;
    int32_t boot_status;
    int32_t audit_status;
    uint32_t pid_version;
    bool has_bsd_info;
    bool has_boot_time;
    bool has_pid_version;
} AALocalProcessIdentity;

// Kernel evidence for this calling process only.
AALocalProcessIdentity aa_local_process_identity(void);

#endif
