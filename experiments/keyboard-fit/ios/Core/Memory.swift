import Darwin
import os

struct Memory: Codable {
    /// `phys_footprint`, which iOS counts against the keyboard.
    var footprint: Int
    /// The most the footprint has been since the process started.
    var peak: Int
    /// What `os_proc_available_memory` says is left. 0 where there is no limit, as in the Simulator.
    var available: Int

    static func now() -> Memory {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        precondition(result == KERN_SUCCESS)
        return Memory(
            footprint: Int(info.phys_footprint),
            peak: Int(info.ledger_phys_footprint_peak),
            available: os_proc_available_memory()
        )
    }
}
