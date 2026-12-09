import Foundation
import Darwin
import CryptoKit
#if SWIFT_PACKAGE
import IdentityProof
#endif

final class SchedulerCheckpointStore {
    private let path: String
    private(set) var record: SchedulerQueueCheckpoint

    init(root: String, name: String) throws {
        guard AgentSessionPolicy.validName(name) else { try fail("Invalid checkpoint name.",code:4) }
        path = root + "/scheduler-queue-" + name + ".json"
        let fd = open(path,O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK)
        if fd < 0 {
            guard errno == ENOENT else { try fail("Cannot open queue checkpoint.",code:6) }
            record = .init()
        } else {
            defer { close(fd) }
            var info = stat()
            guard fstat(fd,&info)==0, (info.st_mode & S_IFMT)==S_IFREG, info.st_uid==getuid(),
                  info.st_nlink==1, info.st_mode & 0o077==0, info.st_size>0, info.st_size<=65536 else {
                try fail("Invalid private queue checkpoint.",code:6)
            }
            var data=Data(), buffer=[UInt8](repeating:0,count:8192)
            while true {
                let n=Darwin.read(fd,&buffer,buffer.count)
                if n<0 && errno==EINTR { continue }
                guard n>=0,n<=65536-data.count else { try fail("Incomplete queue checkpoint.",code:6) }
                if n==0 { break }
                data.append(buffer,count:n)
            }
            guard data.count==Int(info.st_size),let value=try? JSONDecoder().decode(SchedulerQueueCheckpoint.self,from:data),
                  value.isValid else { try fail("Invalid or unsupported queue checkpoint schema.",code:6) }
            record=value
        }
        var recovered=record
        recovered.recover()
        try commit(recovered)
    }

    func commit(_ next: SchedulerQueueCheckpoint) throws {
        guard record.permitsSuccessor(next) else { try fail("Invalid checkpoint transition.",code:6) }
        try publishPrivateRecord(JSONEncoder().encode(next),to:path)
        record=next
    }

    static func digest(_ plan: SchedulerPlan, pins: [SchedulerPinnedBinding]) throws -> String {
        guard pins.count == plan.tasks.count else {
            try fail("Checkpoint binding count mismatch.", code:6)
        }
        let rows: [[String:Any]] = plan.tasks.enumerated().map { i,task in
            let pin=pins[i]
            return ["id":task.id,"session":task.session,"argv":task.argv,"priority":task.priority,
                    "depends_on":task.dependsOn,"pid":Int(pin.pid),"window":Int(pin.windowID),
                    "focus":pin.session,"birth":pin.birth]
        }
        let value: [String:Any] = ["tasks":rows,"slots":plan.slots,"timeout":plan.timeoutMs,
                                    "adaptive":plan.adaptive,"interval":plan.interactionIntervalMs,
                                    "id":plan.batchID ?? ""]
        let data=try JSONSerialization.data(withJSONObject:value,options:[.sortedKeys,.withoutEscapingSlashes])
        return SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined()
    }
}
