import Darwin

/// Whether one process descends from another, by walking parent pids. The app uses it to accept a hook's line
/// only from a process beneath the agent running in the tab the line names.
public enum ProcessAncestry {
    /// The most parents a walk looks at; a deeper tree, or a cycle in a table, ends the walk.
    public static let maxSteps = 64

    /// Whether `pid` is `ancestor` or beneath it. Launchd (1) and no process (0 or less) are never an ancestor
    /// here, so a walk that reaches launchd ends false.
    public static func descends(_ pid: pid_t, from ancestor: pid_t, parent: (pid_t) -> pid_t?) -> Bool {
        guard ancestor > 1 else { return false }
        var current = pid
        var steps = 0
        while true {
            if current == ancestor { return true }
            if current <= 1 || steps == maxSteps { return false }
            guard let next = parent(current) else { return false }
            current = next
            steps += 1
        }
    }

    /// `pid` and its parents in order, up to launchd or `maxSteps` parents: a snapshot that a walk can be made
    /// on after the processes in it have gone.
    public static func chain(from pid: pid_t, parent: (pid_t) -> pid_t?) -> [pid_t] {
        var chain = [pid]
        var current = pid
        while current > 1, chain.count <= maxSteps, let next = parent(current) {
            chain.append(next)
            current = next
        }
        return chain
    }

    /// The parent of a running process, from the kernel, or nil when there is no such process.
    public static func parent(of pid: pid_t) -> pid_t? {
        guard pid >= 0 else { return nil }
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&name, u_int(name.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return info.kp_eproc.e_ppid
    }
}
