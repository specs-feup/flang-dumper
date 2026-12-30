// Part of the WebAssembly tool's loader, which prints each line with Module.print
// or Module.printErr. The defaults are console.log() and console.error(), but
// Node.js only writes to a pipe when its event loop runs, and callMain() never
// returns to it. A large dump would wait in memory until the end, where Node.js
// can fail to write it all at once and silently lose the rest.
if (ENVIRONMENT_IS_NODE) {
  const { writeSync } = require("node:fs");
  const sleeper = new Int32Array(new SharedArrayBuffer(4));

  const lineWriter = (fd) => (line) => {
    let bytes = Buffer.from(line + "\n");
    while (bytes.length > 0) {
      try {
        bytes = bytes.subarray(writeSync(fd, bytes));
      } catch (error) {
        // The pipe is full, and something else in the process made it non-blocking
        if (error.code !== "EAGAIN") {
          throw error;
        }
        Atomics.wait(sleeper, 0, 0, 1);
      }
    }
  };
  Module["print"] ??= lineWriter(1);
  Module["printErr"] ??= lineWriter(2);
}
