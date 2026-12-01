var CALL = 1;
// quickjs-ng #1865 (c835951869) and 691775ba60: more than 65535 captured variables wrap a 16-bit count.
// Compile only: head says whether the engine takes the function a fixed engine refuses with a SyntaxError.
var r = [];
try { var f = Function("a,".repeat(65534) + "a", "var x; (() => x); return arguments;"); r.push("1865 compiled: " + typeof f); } catch (e) { r.push("1865 refused: " + e); }
try {
  var n = 32768;
  var inner = Function("a,".repeat(n - 1) + "a", "return function(" + "a,".repeat(1000) + "z," + "a,".repeat(n - 1002) + "a" + ") { return eval('z'); }")();
  r.push("eval-closure outer compiled: " + typeof inner);
} catch (e) { r.push("eval-closure refused: " + e); }
if (typeof CALL !== "undefined") { try { r.push("1865 call: " + typeof f(1, 2, 3)); } catch (e) { r.push("1865 call threw " + e); } try { r.push("eval call: " + inner()); } catch (e) { r.push("eval call threw " + e); } }
throw new Error("PROBE " + r.join(" | "));
