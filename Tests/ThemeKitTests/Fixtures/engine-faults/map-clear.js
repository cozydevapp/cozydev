// quickjs-ng issue #1907 (fixed on master in b15a5f1acd, after v0.18.0): Map.prototype.clear frees the cached next record.
// Repeated with allocations between, so the freed record's memory is reused before clear() reads it.
var out = [];
for (var round = 0; round < 2000; round++) {
    const m = new Map();
    m.set("a", 0);
    m.set("b", 0);
    for (var k = 0; k < 3; k++) m.set("k" + k, k);
    let it = m.keys();
    it.next(); it.next();
    m.delete("b");
    // an object whose freeing allocates/frees more, held by record "a" with the iterator
    m.set("a", it);
    it = null;
    m.clear();
    out.push(m.size);
}
throw new Error("PROBE 1907 survived " + out.length + " rounds, sizes sum " + out.reduce((a, b) => a + b, 0));
