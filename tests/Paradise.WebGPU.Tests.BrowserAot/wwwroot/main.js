// EXPERIMENTAL: starts the NativeAOT-LLVM build with the dotnet.js that compiler ships (DotNetJsApi), which has the
// WebAssembly SDK's hosting API but no boot manifest: runMain takes the assembly's name.
import { dotnet } from './dotnet.js';

const assembly = 'Paradise.WebGPU.Tests.BrowserAot';
const lines = [];
// Runner.Log, a JSImport
globalThis.paradiseLog = line => {
    lines.push(line);
    console.log(line);
};

try {
    const { runMain, getAssemblyExports } = await dotnet.create();
    const exitCode = await runMain(assembly, []);
    // Runner.Failures, a JSExport
    const failures = (await getAssemblyExports(assembly)).Runner.Failures();
    console.log(`exit code ${exitCode}, failures ${failures}, ${lines.length} lines logged`);
    document.title = exitCode === 0 && failures === 0 && lines.at(-1) === 'PASS' ? 'PASS' : 'FAIL';
} catch (e) {
    console.error(e);
    document.title = 'FAIL';
}
