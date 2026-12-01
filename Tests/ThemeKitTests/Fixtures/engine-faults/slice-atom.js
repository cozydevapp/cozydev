// quickjs-ng 16ae78260b: a string slice interned as an atom has no terminator; C string users read past it.
const parent = "0".repeat(1999) + "1" + "7".repeat(1000);
const slice = parent.substring(0, 2000);
const holder = {}; holder[slice] = 1;
const desc = Symbol(slice).description;
const read = [parseFloat(desc), parseInt(desc, 10), Number(desc), parseFloat(Object.keys(holder)[0])];
// 1 is right; 17777... means bytes past the string were read. Only a wrong value throws.
if (read.some((v) => v !== 1)) throw new Error("PROBE slice read " + read.join(" "));
