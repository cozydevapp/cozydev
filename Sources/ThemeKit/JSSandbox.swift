import CQuickJS
import Foundation

/// What one sandbox run may spend.
public struct JSBudget: Sendable {
    /// Calls of the interrupt handler, which QuickJS-ng makes about every 10 000 bytecode steps (backward
    /// jumps, calls and long built-ins count) [mitt]. The count is deterministic: the same scripts and
    /// argument always spend the same ticks.
    public var interruptTicks = 20_000
    public var heapBytes = 256 << 20
    public var stackBytes = 1 << 20
    /// Wall-clock seconds [mitt]. Ticks bound what bytecode does, but a few built-ins run long in C
    /// between polls of the interrupt handler, or never poll at all; the clock bounds those. It only
    /// ever ends a run, so a run that succeeds is as deterministic as before.
    public var seconds = 30.0
    /// What a run may hand out as bytes, all its buffers together (`JSSandbox.bytesCap` unless scaled).
    public var bytes = JSSandbox.bytesCap

    public init(
        interruptTicks: Int = 20_000, heapBytes: Int = 256 << 20, stackBytes: Int = 1 << 20, seconds: Double = 30,
        bytes: Int = JSSandbox.bytesCap
    ) {
        self.interruptTicks = interruptTicks
        self.heapBytes = heapBytes
        self.stackBytes = stackBytes
        self.seconds = seconds
        self.bytes = bytes
    }

    /// The budget for a run of a denser density or a larger canvas: its ticks, heap, seconds and the bytes it hands
    /// out times `factor` (a density's square times the canvas's area), each rounded up; the stack as it was. The
    /// factor is held to 1...96 (density 4's square on a screen canvas of area 6), 1 when it is not finite, so no
    /// budget is made smaller or overflows. The heap is held to `largestHeap` however large the factor (a budget
    /// already over it keeps its own), so it stays a guard on a Mac of 16 GB.
    public func scaled(by factor: Double) -> JSBudget {
        let f = factor.isFinite ? min(max(factor, 1), 96) : 1
        func times(_ n: Int) -> Int { Int((Double(n) * f).rounded(.up)) }
        return JSBudget(
            interruptTicks: times(interruptTicks), heapBytes: min(times(heapBytes), max(heapBytes, Self.largestHeap)),
            stackBytes: stackBytes, seconds: seconds * f, bytes: times(bytes))
    }

    /// The most heap a scaled budget gives a run: 6 GB.
    public static let largestHeap = 6_000_000_000

    /// What a glyph bake may spend: twice what the probe's pond spent, drawn whole and held (5 861 frames, 2.1 million
    /// cells: 253 312 ticks, 95 s and a heap of 724 MB on a MacBook on mains), each rounded up to two figures.
    public static let glyphs = JSBudget(interruptTicks: 510_000, heapBytes: 1_500_000_000, seconds: 200)
}

public enum JSSandboxError: Error, Equatable {
    /// The run spent its interrupt ticks; a script cannot catch this.
    case budget(ticks: Int)
    /// The run passed its wall-clock seconds; a script cannot catch this either.
    case time(seconds: Double)
    /// An allocation would have passed the heap cap, and the script did not catch it.
    case memory
    /// A script threw, or did not parse: the error and its stack, which names the script and line.
    case exception(String)
    /// The call returned something other than an object or an array (a function counts as not).
    case notAnObject
}

/// A locked QuickJS-ng: a fresh runtime per run with only the base objects, eval, JSON, Map/Set, the
/// typed arrays and Promise. There is no Date, no performance, no module loader, no job loop and no
/// quickjs-libc, so nothing a script does can read the clock, a file, the network or the environment,
/// and Math.random throws. Time, heap and stack are capped by the budget.
public final class JSSandbox {
    public let budget: JSBudget

    /// The most bytes a run hands out, all its buffers together, unless its budget is scaled [mitt]: a glyph theme's
    /// decoded cap is 16 MiB, and a ruling may raise it to 24 MiB for a theme that does not fit. A denser density's run
    /// has this times the density's square (`JSBudget.scaled(by:)`). More is an error.
    public static let bytesCap = 24 << 20

    public init(budget: JSBudget) {
        self.budget = budget
    }

    /// Evaluates the scripts in order as global code, then returns JSON.stringify(<call>(<argument>)), compact; or,
    /// with `layout` (a global function's name, dotted for a property of a global: "cozy.text"), what that function
    /// makes of the result, which must be a string. With `also` (a function's path, as `layout`'s), that function is
    /// called with no argument after `call`, and `also` is JSON.stringify of what it returned. `argument` is JSON.
    /// When the result has a key `bytes`, it must be a list of ArrayBuffers: they are copied out, in order, as `bytes`,
    /// and the key is taken off the result before it is made JSON; together they may not pass the budget's `bytes`. `ticks` is
    /// the interrupt ticks spent; `heapPeak` is the largest heap that JS_ComputeMemoryUsage reported after a script,
    /// after the call and after the JSON was made, which is a lower bound of the true peak (garbage made and freed
    /// within a script or a call is not seen).
    ///
    /// The run stops with `.time` once its seconds have passed: at the next poll of the interrupt handler
    /// when the code polls, and otherwise when this call stops waiting, a second later. A built-in that
    /// never polls cannot be stopped from outside its thread, so after that second this call returns
    /// while the run's thread goes on, holding its heap, until the built-in returns or the process exits.
    /// cozydev-theme exits on that failure; a caller in a long-lived process should do the same, or run
    /// the sandbox in a child process.
    public func run(
        scripts: [(name: String, source: String)], call: String, argument: String, layout: String? = nil,
        also: String? = nil
    ) throws -> (json: String, ticks: Int, heapPeak: Int, also: String?, bytes: [Data]) {
        // QuickJS-ng's stack cap only measures; the thread must really have the stack. Swift's own
        // threads (a test's, a task's) can have as little as 512 KiB, so every run gets a thread with
        // the cap plus room for the frames around the interpreter.
        let box = OutcomeBox()
        let done = DispatchSemaphore(value: 0)
        let budget = self.budget
        let thread = Thread {
            box.outcome = Run(budget: budget).perform(
                scripts: scripts, call: call, argument: argument, layout: layout, also: also)
            done.signal()
        }
        let page = Int(getpagesize())
        let wanted = budget.stackBytes + (4 << 20)
        thread.stackSize = (wanted + page - 1) / page * page
        thread.start()
        // The handler's deadline comes first; this one catches a built-in that never polls. The box is
        // read only when the thread has signalled, so a thread left running never races this read.
        let grace = 1.0
        let waited = done.wait(timeout: .now() + .nanoseconds(Int(nanoseconds(budget.seconds + grace))))
        guard waited == .success else { throw JSSandboxError.time(seconds: budget.seconds) }
        let result = try box.outcome!.get()
        return (json: result.json, ticks: result.ticks, heapPeak: result.heapPeak, also: result.also, bytes: result.bytes)
    }
}

private final class OutcomeBox: @unchecked Sendable {
    var outcome: Result<RunResult, JSSandboxError>?
}

private struct RunResult {
    var json: String
    var ticks: Int
    var heapPeak: Int
    var also: String?
    var bytes: [Data]
}

/// The ticks counted by the interrupt handler, which QuickJS-ng gives back as its opaque pointer, and the
/// deadline it watches. Only the run's own thread touches it.
private final class TickCounter {
    let limit: Int
    let seconds: Double
    let deadline: UInt64
    var ticks = 0
    var timedOut = false

    init(limit: Int, seconds: Double) {
        self.limit = limit
        self.seconds = seconds
        deadline = DispatchTime.now().uptimeNanoseconds &+ nanoseconds(seconds)
    }

    /// Why the run must stop, once it must. Once past the ticks or the deadline every later poll
    /// interrupts too, so code that runs while an error is being shown (a hostile toString) stops at once.
    var stop: JSSandboxError? {
        if timedOut { return .time(seconds: seconds) }
        if ticks > limit { return .budget(ticks: limit) }
        return nil
    }

    /// One poll of the interrupt handler.
    func poll() -> Bool {
        ticks += 1
        if !timedOut, DispatchTime.now().uptimeNanoseconds >= deadline { timedOut = true }
        return stop != nil
    }
}

/// `seconds` in nanoseconds, kept to about 30 years so no clock arithmetic overflows.
private func nanoseconds(_ seconds: Double) -> UInt64 {
    let capped = seconds.isNaN ? 0 : min(max(seconds, 0), 1e9)
    return UInt64(capped * 1e9)
}

private let interruptHandler: @convention(c) (OpaquePointer?, UnsafeMutableRawPointer?) -> Int32 = { _, opaque in
    guard let opaque else { return 1 }
    return Unmanaged<TickCounter>.fromOpaque(opaque).takeUnretainedValue().poll() ? 1 : 0
}

/// Replaces Math.random with a function that throws, and keeps it from being put back. And locks how an error's stack
/// is made: fifty frames, in the engine's own text, since the bake reads a theme's source rows from it (cozy.js's
/// chainHere) and a script must not swap in its own Error.prepareStackTrace. The engine keeps both in its context, so
/// once their setters are replaced by fixed values nothing a script does reaches them.
private let lockdown = """
    Object.defineProperty(Math, "random", {
      value: function random() { throw new Error("Math.random is not allowed; use cozy.rand(seed)"); },
      writable: false, enumerable: false, configurable: false
    });
    Error.stackTraceLimit = 50;
    Error.prepareStackTrace = undefined;
    Object.defineProperty(Error, "stackTraceLimit", {value: 50, writable: false, enumerable: false, configurable: false});
    Object.defineProperty(Error, "prepareStackTrace", {
      value: undefined, writable: false, enumerable: false, configurable: false
    });
    """

/// JS_UNDEFINED and JS_NULL, which are C macros Swift cannot import.
private func special<Tag: BinaryInteger>(_ tag: Tag) -> JSValue {
    JSValue(u: JSValueUnion(uint64: 0), tag: Int64(tag))
}

/// One run, on the thread that made its runtime.
private struct Run {
    let budget: JSBudget

    func perform(
        scripts: [(name: String, source: String)], call: String, argument: String, layout: String?, also: String?
    ) -> Result<RunResult, JSSandboxError> {
        // The handler holds the counter unretained, so it lives until the runtime is gone.
        let counter = TickCounter(limit: budget.interruptTicks, seconds: budget.seconds)
        defer { withExtendedLifetime(counter) {} }
        guard let rt = JS_NewRuntime() else { return .failure(.memory) }
        defer { JS_FreeRuntime(rt) }
        JS_SetMemoryLimit(rt, budget.heapBytes)
        JS_SetMaxStackSize(rt, budget.stackBytes)
        JS_SetCanBlock(rt, false)
        JS_SetInterruptHandler(rt, interruptHandler, Unmanaged.passUnretained(counter).toOpaque())

        guard let ctx = JS_NewContextRaw(rt) else { return .failure(.memory) }
        defer { JS_FreeContext(ctx) }
        // Promise is beyond the plan's list: without it QuickJS-ng v0.18.0 leaks the objects an async
        // function or an import() makes, and a debug build aborts on the leak. It reads no clock and
        // does no I/O, and its jobs never run, since nothing here runs pending jobs.
        let intrinsics = [
            JS_AddIntrinsicBaseObjects(ctx), JS_AddIntrinsicEval(ctx), JS_AddIntrinsicJSON(ctx),
            JS_AddIntrinsicMapSet(ctx), JS_AddIntrinsicTypedArrays(ctx), JS_AddIntrinsicPromise(ctx),
        ]
        guard intrinsics.allSatisfy({ $0 == 0 }) else { return .failure(.memory) }

        var session = Session(ctx: ctx, rt: rt, counter: counter, bytesCap: budget.bytes)
        if case .failure(let error) = session.evaluate(lockdown, name: "<sandbox>") {
            return .failure(error)
        }
        counter.ticks = 0
        session.heapPeak = 0

        // QuickJS-ng throws an interrupt as an error a script's try cannot catch, but a few engine paths drop a
        // pending exception all the same: an async generator's body rejects its promise with it, and the script goes
        // on. The counter still knows, and is asked after every step.
        for script in scripts {
            if case .failure(let error) = session.evaluate(script.source, name: script.name) {
                return .failure(error)
            }
            if let stop = counter.stop { return .failure(stop) }
        }
        let json = session.call(call, argument: argument, layout: layout)
        if let stop = counter.stop { return .failure(stop) }
        let text: String
        switch json {
        case .success(let made): text = made
        case .failure(let error): return .failure(error)
        }
        var alsoText: String?
        if let also {
            let made = session.called(also)
            if let stop = counter.stop { return .failure(stop) }
            switch made {
            case .success(let text): alsoText = text
            case .failure(let error): return .failure(error)
            }
        }
        return .success(
            RunResult(json: text, ticks: counter.ticks, heapPeak: session.heapPeak, also: alsoText, bytes: session.bytes))
    }
}

/// The calls on one context. Every JSValue made here is freed here: QuickJS-ng's runtime checks in a
/// debug build that nothing is left when it is freed.
private struct Session {
    let ctx: OpaquePointer
    let rt: OpaquePointer
    let counter: TickCounter
    /// The most bytes the result may hand out, the budget's.
    let bytesCap: Int
    var heapPeak = 0
    /// The buffers the call's result handed out under `bytes`, copied while the runtime lives.
    var bytes: [Data] = []

    mutating func evaluate(_ source: String, name: String) -> Result<Void, JSSandboxError> {
        // JS_Eval reads one byte past the length, which must be a NUL.
        let bytes = Array(source.utf8) + [0]
        let value = bytes.withUnsafeBufferPointer { buffer in
            buffer.withMemoryRebound(to: CChar.self) {
                JS_Eval(ctx, $0.baseAddress, bytes.count - 1, name, Int32(JS_EVAL_TYPE_GLOBAL))
            }
        }
        defer { JS_FreeValue(ctx, value) }
        if JS_IsException(value) { return .failure(pendingError()) }
        sampleHeap()
        return .success(())
    }

    mutating func call(_ name: String, argument: String, layout: String? = nil) -> Result<String, JSSandboxError> {
        let global = JS_GetGlobalObject(ctx)
        defer { JS_FreeValue(ctx, global) }
        let function = JS_GetPropertyStr(ctx, global, name)
        defer { JS_FreeValue(ctx, function) }
        if JS_IsException(function) { return .failure(pendingError()) }
        guard JS_IsFunction(ctx, function) else { return .failure(.exception("\(name) is not a function")) }

        let bytes = Array(argument.utf8) + [0]
        var parsed = bytes.withUnsafeBufferPointer { buffer in
            buffer.withMemoryRebound(to: CChar.self) {
                JS_ParseJSON(ctx, $0.baseAddress, bytes.count - 1, "<argument>")
            }
        }
        defer { JS_FreeValue(ctx, parsed) }
        if JS_IsException(parsed) { return .failure(pendingError()) }

        let result = JS_Call(ctx, function, special(JS_TAG_UNDEFINED), 1, &parsed)
        defer { JS_FreeValue(ctx, result) }
        if JS_IsException(result) { return .failure(pendingError()) }
        sampleHeap()
        guard JS_IsObject(result), !JS_IsFunction(ctx, result) else { return .failure(.notAnObject) }
        if case .failure(let error) = takeBytes(from: result) { return .failure(error) }

        if let layout { return laidOut(result, by: layout) }
        return stringified(result)
    }

    /// JSON.stringify of what the global function at `path` ("cozy.rows") returns when called with no argument; it
    /// must be an object or an array.
    mutating func called(_ path: String) -> Result<String, JSSandboxError> {
        let found = function(at: path)
        guard case .success(let (holder, function)) = found else { return found.map { _ in "" } }
        defer {
            JS_FreeValue(ctx, holder)
            JS_FreeValue(ctx, function)
        }
        let result = JS_Call(ctx, function, holder, 0, nil)
        defer { JS_FreeValue(ctx, result) }
        if JS_IsException(result) { return .failure(pendingError()) }
        sampleHeap()
        guard JS_IsObject(result), !JS_IsFunction(ctx, result) else { return .failure(.notAnObject) }
        return stringified(result)
    }

    /// Copies the ArrayBuffers listed under `bytes` in `result` into `bytes`, then deletes the key, so the JSON keeps
    /// only the rest. No key, or one that is undefined, hands out nothing.
    private mutating func takeBytes(from result: JSValue) -> Result<Void, JSSandboxError> {
        let key = JS_NewAtom(ctx, "bytes")
        defer { JS_FreeAtom(ctx, key) }
        let list = JS_GetProperty(ctx, result, key)
        defer { JS_FreeValue(ctx, list) }
        if JS_IsException(list) { return .failure(pendingError()) }
        if JS_IsUndefined(list) { return .success(()) }
        guard JS_IsArray(list) else { return .failure(.exception("bytes is not a list of ArrayBuffers")) }
        var count: Int64 = 0
        if JS_GetLength(ctx, list, &count) < 0 { return .failure(pendingError()) }
        var taken: [Data] = []
        var total = 0
        for index in 0..<max(count, 0) {
            let item = JS_GetPropertyUint32(ctx, list, UInt32(truncatingIfNeeded: index))
            defer { JS_FreeValue(ctx, item) }
            if JS_IsException(item) { return .failure(pendingError()) }
            guard JS_IsArrayBuffer(item) else { return .failure(.exception("bytes[\(index)] is not an ArrayBuffer")) }
            var size = 0
            let start = JS_GetArrayBuffer(ctx, &size, item)
            // A detached buffer throws; an empty one may have no storage at all.
            if start == nil, JS_HasException(ctx) { return .failure(pendingError()) }
            total += size
            guard total <= bytesCap else {
                return .failure(.exception("bytes come to more than \(bytesCap) bytes"))
            }
            taken.append(start.map { Data(bytes: $0, count: size) } ?? Data())
        }
        let deleted = JS_DeleteProperty(ctx, result, key, 0)
        if deleted < 0 { return .failure(pendingError()) }
        guard deleted == 1 else { return .failure(.exception("bytes cannot be taken off the result")) }
        bytes = taken
        return .success(())
    }

    /// `value` as compact JSON.
    private mutating func stringified(_ value: JSValue) -> Result<String, JSSandboxError> {
        let json = JS_JSONStringify(ctx, value, special(JS_TAG_UNDEFINED), special(JS_TAG_UNDEFINED))
        defer { JS_FreeValue(ctx, json) }
        if JS_IsException(json) { return .failure(pendingError()) }
        // An object whose toJSON returns undefined stringifies to undefined.
        guard JS_IsString(json), let text = string(json) else { return .failure(.notAnObject) }
        sampleHeap()
        return .success(text)
    }

    /// The global function at `path`, dotted for a property of a global, and the object it is a property of; the
    /// caller frees both.
    private func function(at path: String) -> Result<(holder: JSValue, function: JSValue), JSSandboxError> {
        var holder = JS_GetGlobalObject(ctx)
        var function = JS_DupValue(ctx, holder)
        for part in path.split(separator: ".") {
            JS_FreeValue(ctx, holder)
            holder = function
            function = JS_GetPropertyStr(ctx, holder, String(part))
            if JS_IsException(function) {
                JS_FreeValue(ctx, holder)
                return .failure(pendingError())
            }
        }
        guard JS_IsFunction(ctx, function) else {
            JS_FreeValue(ctx, holder)
            JS_FreeValue(ctx, function)
            return .failure(.exception("\(path) is not a function"))
        }
        return .success((holder: holder, function: function))
    }

    /// The text the global function at `path` ("cozy.text") makes of `value`; it must be a string.
    private mutating func laidOut(_ value: JSValue, by path: String) -> Result<String, JSSandboxError> {
        let found = function(at: path)
        guard case .success(let (holder, function)) = found else { return found.map { _ in "" } }
        defer {
            JS_FreeValue(ctx, holder)
            JS_FreeValue(ctx, function)
        }
        var argument = value
        let text = JS_Call(ctx, function, holder, 1, &argument)
        defer { JS_FreeValue(ctx, text) }
        if JS_IsException(text) { return .failure(pendingError()) }
        guard JS_IsString(text), let made = string(text) else {
            return .failure(.exception("\(path) did not make a string"))
        }
        sampleHeap()
        return .success(made)
    }

    /// The error that the last call left pending, as the case the caller sees.
    private func pendingError() -> JSSandboxError {
        let exception = JS_GetException(ctx)
        defer { JS_FreeValue(ctx, exception) }
        let error = describe(exception)
        // Showing the error can run the script's own code (a toString, a getter), which spends ticks too.
        return counter.stop ?? error
    }

    private func describe(_ exception: JSValue) -> JSSandboxError {
        if let stop = counter.stop { return stop }
        guard JS_IsError(exception) else {
            return .exception(string(exception) ?? "an exception that cannot be shown")
        }
        let message = property(exception, "message")
        let name = property(exception, "name")
        if name == "InternalError", message == "out of memory" { return .memory }
        // Stack overflows are a RangeError in QuickJS-ng, which says "stack" in its message.
        var text = string(exception) ?? "\(name ?? "Error"): \(message ?? "")"
        if let stack = property(exception, "stack"), !stack.isEmpty {
            text += "\n" + stack
        }
        return .exception(text.trimmingCharacters(in: .newlines))
    }

    /// A property of `object` as a string, when it is one. Reading it runs the script's getter, if it has
    /// one; that code is bounded like any other, and pendingError asks the counter again afterwards.
    private func property(_ object: JSValue, _ key: String) -> String? {
        let value = JS_GetPropertyStr(ctx, object, key)
        defer { JS_FreeValue(ctx, value) }
        if JS_IsException(value) {
            JS_FreeValue(ctx, JS_GetException(ctx))
            return nil
        }
        return JS_IsString(value) ? string(value) : nil
    }

    /// `value` as a Swift string, or nil when converting it threw (a Symbol, a hostile toString).
    private func string(_ value: JSValue) -> String? {
        var length = 0
        guard let chars = JS_ToCStringLen(ctx, &length, value) else {
            JS_FreeValue(ctx, JS_GetException(ctx))
            return nil
        }
        defer { JS_FreeCString(ctx, chars) }
        let bytes = UnsafeRawBufferPointer(start: chars, count: length)
        return String(decoding: bytes, as: UTF8.self)
    }

    private mutating func sampleHeap() {
        var usage = JSMemoryUsage()
        JS_ComputeMemoryUsage(rt, &usage)
        heapPeak = max(heapPeak, Int(usage.malloc_size))
    }
}
