import Foundation
import Testing
@testable import ThemeKit

/// Runs `source` as one script and returns what `f(argument)` gave, or the error it threw.
private func run(_ source: String, argument: String = "null", budget: JSBudget = JSBudget()) -> Result<String, JSSandboxError> {
    do {
        let result = try JSSandbox(budget: budget).run(scripts: [(name: "test.js", source: source)], call: "f", argument: argument)
        return .success(result.json)
    } catch let error as JSSandboxError {
        return .failure(error)
    } catch {
        Issue.record("an error that is not a JSSandboxError: \(error)")
        return .failure(.exception("\(error)"))
    }
}

/// The message of the exception a run ended with, or nil when it ended otherwise.
private func exception(_ result: Result<String, JSSandboxError>) -> String? {
    if case .failure(.exception(let message)) = result { return message }
    return nil
}

@Test func returnsJSON() {
    #expect(run("function f(a){return {x:a.y+1}}", argument: "{\"y\":1}") == .success("{\"x\":2}"))
}

@Test func noDate() {
    #expect(run("function f(){return {t: typeof Date}}") == .success("{\"t\":\"undefined\"}"))
}

@Test func noRandom() throws {
    let message = try #require(exception(run("function f(){return Math.random()}")))
    #expect(message.contains("Math.random is not allowed; use cozy.rand(seed)"))
    // Nor can a theme put it back.
    let restored = run("function f(){Math.random = function(){return 0.5}; return Math.random()}")
    #expect(exception(restored)?.contains("Math.random is not allowed") == true)
}

@Test func noModulesOrIO() throws {
    let types = run("function f(){return {t: [typeof std, typeof os, typeof require, typeof fetch, typeof setTimeout].join(' ')}}")
    #expect(types == .success("{\"t\":\"undefined undefined undefined undefined undefined\"}"))
    let message = try #require(exception(run("import x from 'y'\nfunction f(){return 1}")))
    #expect(message.contains("SyntaxError"))
}

@Test func endlessLoopStops() {
    let start = ContinuousClock.now
    #expect(run("function f(){for(;;){}}") == .failure(.budget(ticks: 20_000)))
    #expect(ContinuousClock.now - start < .seconds(2))
    // The stop cannot be caught, and global code is counted too.
    let budget = JSBudget(interruptTicks: 50)
    #expect(run("function f(){for(;;){try{for(;;){}}catch(e){}}}", budget: budget) == .failure(.budget(ticks: 50)))
    #expect(run("for(;;){}\nfunction f(){return 1}", budget: budget) == .failure(.budget(ticks: 50)))
}

@Test func slowBuiltInsStopAtTheDeadline() {
    // lastIndexOf over 2^53 - 1 missing elements polls, but spends seconds per thousand ticks.
    let start = ContinuousClock.now
    let source = "function f(){return {i: [].lastIndexOf.call({length: 2**53-1}, 1)}}"
    #expect(run(source, budget: JSBudget(seconds: 1)) == .failure(.time(seconds: 1)))
    #expect(ContinuousClock.now - start < .seconds(3))
}

@Test func aScriptCannotReplaceHowAStackIsPrepared() {
    // The bake reads its source rows from the engine's own stack text, so a theme must not be able to put its own
    // text there through Error.prepareStackTrace.
    let source = """
        "use strict";
        function f() {
          try { Error.prepareStackTrace = () => "forged"; } catch (e) {}
          return {stack: new Error("x").stack};
        }
        """
    guard case .success(let json) = run(source) else {
        Issue.record("the run failed: \(run(source))")
        return
    }
    #expect(!json.contains("forged"), "\(json)")
    #expect(json.contains("test.js:4"), "\(json)")
}

@Test func anInterruptAnAsyncGeneratorSwallowsStillEndsTheRun() {
    // QuickJS-ng makes an interrupt uncatchable, but an async generator's body hands what it throws to its promise as
    // a rejection, the interrupt included, and the script goes on; the run must not succeed past its budget anyway.
    let budget = JSBudget(interruptTicks: 50)
    let global = "(async function*(){ for(;;){} })().next();\nfunction f(){ return {done: true}; }"
    #expect(run(global, budget: budget) == .failure(.budget(ticks: 50)))
    let inCall = "function f(){ (async function*(){ for(;;){} })().next(); return {done: true}; }"
    #expect(run(inCall, budget: budget) == .failure(.budget(ticks: 50)))
}

@Test func memoryStops() {
    let source = "function f(){const a=[]; for(let i=0;i<64;i++){a.push(new Array(1<<20).fill(i))} return a.length}"
    #expect(run(source) == .failure(.memory))
    // It cannot be caught: QuickJS-ng makes every InternalError uncatchable.
    let caught = "function f(){const a=[]; try{for(let i=0;i<64;i++){a.push(new Array(1<<20).fill(i))}}catch(e){return {caught: true}}}"
    #expect(run(caught) == .failure(.memory))
    // The cap is the budget's.
    #expect(run("function f(){return {n: new Array(1<<20).fill(0).length}}", budget: JSBudget(heapBytes: 4 << 20)) == .failure(.memory))
    #expect(run("function f(){return {n: new Array(1<<20).fill(0).length}}", budget: JSBudget(heapBytes: 64 << 20)) == .success("{\"n\":1048576}"))
}

@Test func deepRecursionStops() throws {
    let message = try #require(exception(run("function f(){return f()+1}")))
    #expect(message.contains("stack"))
}

@Test func sameInputSameBytes() throws {
    let source = """
        function f(a) {
          const layers = [];
          for (let i = 0; i < a.n; i++) {
            layers.push({name: "layer" + i, items: Array.from({length: 40}, (_, k) => ({x: k * 1.5, y: i / 3}))});
          }
          return {name: "doc", layers, tags: new Map([["a", 1]]).size};
        }
        """
    let sandbox = JSSandbox(budget: JSBudget())
    let first = try sandbox.run(scripts: [(name: "doc.js", source: source)], call: "f", argument: "{\"n\": 300}")
    let second = try JSSandbox(budget: JSBudget()).run(scripts: [(name: "doc.js", source: source)], call: "f", argument: "{\"n\": 300}")
    #expect(first.json == second.json)
    #expect(first.ticks == second.ticks)
    #expect(first.ticks > 0)
    #expect(first.heapPeak > 0)
}

@Test func errorsNameTheScriptAndLine() throws {
    let message = try #require(exception(run("function f(){\n  return nothing.here\n}")))
    #expect(message.contains("ReferenceError"))
    #expect(message.contains("test.js:2"))
}

@Test func resultMustBeAnObject() {
    #expect(run("function f(){return [1]}") == .success("[1]"))
    for value in ["undefined", "null", "5", "'doc'", "function(){}"] {
        #expect(run("function f(){return \(value)}") == .failure(.notAnObject), "\(value)")
    }
    // A call that names no function is an exception.
    #expect(exception(run("var g = 1")) != nil)
}

/// With a layout, the result is what that function makes of it, which must be a string.
@Test func layoutMakesTheText() throws {
    let source = "var lib = {text: (v) => 'n=' + v.n}; function f(){return {n: 3}}"
    let laid = try JSSandbox(budget: JSBudget()).run(
        scripts: [(name: "test.js", source: source)], call: "f", argument: "null", layout: "lib.text")
    #expect(laid.json == "n=3")
    #expect(throws: JSSandboxError.self) {
        try JSSandbox(budget: JSBudget()).run(
            scripts: [(name: "test.js", source: "var lib = {text: () => 4}; function f(){return {}}")], call: "f",
            argument: "null", layout: "lib.text")
    }
}

@Test func argumentMustBeJSON() {
    #expect(exception(run("function f(a){return a}", argument: "{nope")) != nil)
}

@Test func asyncCodeIsInertAndSafe() {
    // Promises and async functions run to their first await and no further: no job ever runs.
    let jobs = "function f(){let x = 0; Promise.resolve().then(() => { x = 1 }); queueMicrotask(() => { x = 2 }); return {x}}"
    #expect(run(jobs) == .success("{\"x\":0}"))
    #expect(run("async function g(){await 0; return 1}\nfunction f(){g(); return {}}") == .success("{}"))
    #expect(run("async function* g(){yield 1}\nfunction f(){g().next(); return {}}") == .success("{}"))
    // import() has no loader to reach; its promise never settles.
    #expect(run("function f(){return {p: String(import('x'))}}") == .success("{\"p\":\"[object Promise]\"}"))
    // Nothing that reads time or blocks is there.
    let absent = "function f(){return {t: [typeof performance, typeof WeakRef, typeof Proxy, typeof Atomics.wait].join(' ')}}"
    #expect(run(absent) == .success("{\"t\":\"undefined undefined undefined function\"}"))
    #expect(exception(run("function f(){const b = new Int32Array(new SharedArrayBuffer(4)); return {r: Atomics.wait(b, 0, 0)}}")) != nil)
}

@Test func hostileShapesFailCleanly() {
    #expect(exception(run("function f(){const c = []; c.push(c); return c}"))?.contains("circular") == true)
    #expect(exception(run("function f(){return JSON.parse('['.repeat(100000))}"))?.contains("stack") == true)
    #expect(exception(run("function f(){return {toJSON(){ throw new Error('no') }}}"))?.contains("no") == true)
    #expect(run("function f(){return {toJSON(){ return undefined }}}") == .failure(.notAnObject))
    // An error whose toString loops still ends at the budget.
    let loop = "function f(){const e = new Error('x'); e.toString = function(){for(;;){}}; throw e}"
    #expect(run(loop, budget: JSBudget(interruptTicks: 50)) == .failure(.budget(ticks: 50)))
}

