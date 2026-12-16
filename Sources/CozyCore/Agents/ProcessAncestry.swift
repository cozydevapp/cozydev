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
        process(pid)?.parent
    }

    /// When a running process started, from the kernel, or nil when there is no such process.
    public static func startTime(of pid: pid_t) -> Double? {
        process(pid)?.started
    }

    /// `pid` and its parents as `chain` gives them, each with its executable's name and start time from the same
    /// call to the kernel that gave its parent; "" and 0 for one that is gone before it is read.
    public static func snapshot(of pid: pid_t) -> AgentSocket.Peer {
        var seen: [pid_t: (parent: pid_t, command: String, started: Double)] = [:]
        let ancestry = chain(from: pid) { child in
            guard let found = process(child) else { return nil }
            seen[child] = found
            return found.parent
        }
        let found = ancestry.map { seen[$0] ?? process($0) }
        return AgentSocket.Peer(
            pid: pid, ancestry: ancestry, commands: found.map { $0?.command ?? "" }, started: found.map { $0?.started ?? 0 })
    }

    /// A running process's parent, executable name (as the kernel keeps it, at most 16 bytes) and start time.
    static func process(_ pid: pid_t) -> (parent: pid_t, command: String, started: Double)? {
        guard pid >= 0 else { return nil }
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&name, u_int(name.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
        let command = withUnsafeBytes(of: info.kp_proc.p_comm) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        let start = info.kp_proc.p_un.__p_starttime
        return (info.kp_eproc.e_ppid, command, Double(start.tv_sec) + Double(start.tv_usec) / 1e6)
    }
}

/// A process as the kernel gives it: its executable's path and its arguments, the first being its own name.
public struct ProcessImage: Equatable, Sendable {
    public var path: String
    public var arguments: [String]

    public init(path: String, arguments: [String]) {
        self.path = path
        self.arguments = arguments
    }

    /// The process's path and arguments, from the kernel, or nil when there is no such process or it is not
    /// this user's. Its environment, which the kernel gives after the arguments, is not looked at. Three calls, each
    /// a few microseconds.
    public static func of(_ pid: pid_t) -> ProcessImage? {
        guard pid > 0 else { return nil }
        var pathBuffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count)) > 0 else { return nil }
        let path = String(cString: pathBuffer)

        var name: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&name, u_int(name.count), nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else {
            return nil
        }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&name, u_int(name.count), &bytes, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else {
            return nil
        }
        // The kernel's layout: the count of arguments, the executable's path, the NULs that pad it, then each
        // argument ending in a NUL, and after them the environment.
        let count = bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        var index = MemoryLayout<Int32>.size
        while index < size, bytes[index] != 0 { index += 1 }
        while index < size, bytes[index] == 0 { index += 1 }
        var arguments: [String] = []
        while arguments.count < Int(count), index < size {
            let start = index
            while index < size, bytes[index] != 0 { index += 1 }
            arguments.append(String(decoding: bytes[start..<index], as: UTF8.self))
            index += 1
        }
        return ProcessImage(path: path, arguments: arguments)
    }
}
