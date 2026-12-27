#include "include/AuthorityNativeProbeSupport.h"

#include <libproc.h>
#include <mach/mach.h>
#include <sys/proc_info.h>
#include <sys/sysctl.h>
#include <sys/time.h>
#include <unistd.h>

AALocalProcessIdentity aa_local_process_identity(void) {
    pid_t pid = getpid();
    struct proc_bsdinfo info = {0};
    int bytes = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, sizeof(info));

    struct timeval boot = {0};
    size_t boot_size = sizeof(boot);
    int boot_status = sysctlbyname("kern.boottime", &boot, &boot_size, NULL, 0);

    audit_token_t token = {0};
    mach_msg_type_number_t count = TASK_AUDIT_TOKEN_COUNT;
    kern_return_t audit_status = task_info(mach_task_self(), TASK_AUDIT_TOKEN,
                                         (task_info_t)&token, &count);
    return (AALocalProcessIdentity){
        .pid = pid,
        .parent_pid = info.pbi_ppid,
        .uid = geteuid(),
        .bsd_bytes = bytes,
        .start_sec = info.pbi_start_tvsec,
        .start_usec = info.pbi_start_tvusec,
        .boot_sec = boot.tv_sec,
        .boot_status = boot_status,
        .audit_status = audit_status,
        .pid_version = token.val[7],
        .has_bsd_info = bytes == (int)sizeof(info),
        .has_boot_time = boot_status == 0 && boot_size == sizeof(boot),
        .has_pid_version = audit_status == KERN_SUCCESS && count == TASK_AUDIT_TOKEN_COUNT,
    };
}
