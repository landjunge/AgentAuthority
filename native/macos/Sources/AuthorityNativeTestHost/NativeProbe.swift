import AuthorityNativeProbeSupport

/// Local process metadata. This record never qualifies collector or writer attribution.
public struct NativeProbeEvidence: Encodable, Equatable {
    public let schema = "agent-authority-local-process-probe-v1"
    public let pid: Int32
    public let parentPID: UInt32?
    public let uid: UInt32
    public let bsdBytes: Int32
    public let startSeconds: UInt64?
    public let startMicroseconds: UInt64?
    public let bootSeconds: Int64?
    public let bootStatus: Int32
    public let auditStatus: Int32
    public let pidVersion: UInt32?
    public let writerAttribution = "UNBEKANNT"
    public let providerIdentity = "UNBEKANNT"

    enum CodingKeys: String, CodingKey {
        case schema, pid, uid
        case parentPID = "ppid"
        case bsdBytes = "bsd_bytes"
        case startSeconds = "start_sec"
        case startMicroseconds = "start_usec"
        case bootSeconds = "boot_sec"
        case bootStatus = "boot_status"
        case auditStatus = "audit_status"
        case pidVersion = "pid_version"
        case writerAttribution = "writer_attribution"
        case providerIdentity = "provider_identity"
    }

    public static func current() -> Self {
        Self(aa_local_process_identity())
    }

    init(_ identity: AALocalProcessIdentity) {
        pid = identity.pid
        parentPID = identity.has_bsd_info ? identity.parent_pid : nil
        uid = identity.uid
        bsdBytes = identity.bsd_bytes
        startSeconds = identity.has_bsd_info ? identity.start_sec : nil
        startMicroseconds = identity.has_bsd_info ? identity.start_usec : nil
        bootSeconds = identity.has_boot_time ? identity.boot_sec : nil
        bootStatus = identity.boot_status
        auditStatus = identity.audit_status
        pidVersion = identity.has_pid_version ? identity.pid_version : nil
    }
}
