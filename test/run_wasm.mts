// Runs the WebAssembly tool on a file on disk:
//   node run_wasm.mts <flang-dumper.mjs> <file>
// The tool only sees the directory of the file, at its own path.
import { dirname, resolve } from "node:path";
import { pathToFileURL } from "node:url";

interface FlangDumper {
  FS: {
    mkdirTree(path: string): void;
    mount(type: object, options: { root: string }, mountPoint: string): void;
    filesystems: { NODEFS: object };
  };
  callMain(args: string[]): number;
}

const [loader, file] = process.argv.slice(2).map((path) => resolve(path));
const { default: createDumper }: { default: () => Promise<FlangDumper> } =
  await import(pathToFileURL(loader).href);
const { FS, callMain } = await createDumper();

const root = dirname(file);
FS.mkdirTree(root);
FS.mount(FS.filesystems.NODEFS, { root }, root);
process.exitCode = callMain([file]);
