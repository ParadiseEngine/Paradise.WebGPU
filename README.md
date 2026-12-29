# Paradise.WebGPU

> **Not an official Olve package.** Paradise.WebGPU is [ParadiseEngine](https://github.com/ParadiseEngine)'s fork of [Olve.WebGPU](https://github.com/OliverVea/Olve.WebGPU) by Oliver Vea, forked at its version 0.2.2. It is not affiliated with or endorsed by its author. Report problems with these packages [here](https://github.com/ParadiseEngine/Paradise.WebGPU/issues), not upstream.

## Differences from upstream

- **Names:** the packages are `Paradise.WebGPU`, `Paradise.WebGPU.Native` and `Paradise.WebGPU.Browser`, and the namespace is `Paradise.WebGPU`. Nothing else in the API was renamed, so moving from `Olve.WebGPU` is a change of package references and `using` lines.
- **Every Dawn release, by itself:** upstream releases a new Dawn by itself only when the public API is unchanged, and otherwise waits for a person. Here [`release.yml`](https://github.com/ParadiseEngine/Paradise.WebGPU/blob/main/.github/workflows/release.yml) moves to each Dawn release daily, regenerates, runs the whole CI and publishes, whether the API changed or not. See [Releases and versions](#releases-and-versions).
- **Versions are Dawn's:** a release has the version of the Dawn release it wraps, `20261225.195847.0` for Dawn `v20261225.195847`, and there is one for every Dawn release. Upstream's own versions (0.2.2 at the fork) say nothing of the Dawn inside.

The binding itself, its generator and its checks are upstream's work. The rest of this README is upstream's, with the names changed.

## What it is

A faithful C# mapping of WebGPU, generated from Dawn's `dawn.json` (the source of `webgpu.h`). The same assembly runs on desktop, through Dawn, and in the browser, through Emscripten's emdawnwebgpu.

- **Faithful:** the objects, methods, descriptors and enums of `webgpu.h`, with C# names. Descriptors are structs with webgpu.h's defaults, arrays and strings are spans, and requests (`RequestAdapter`, `MapAsync`, ...) return a task of their callback's arguments: `RequestAdapterResult` has the `Status`, the `Adapter` and the `Message`, with `IsSuccess` and `TryGetValue(out adapter)`.
- **No `unsafe` for callers:** the marshalling is generated, callers pass spans and structs.
- **Nothing on top:** there's no safety layer and no ownership tracking. Handles are `IDisposable` record structs whose `Dispose` is webgpu.h's `Release`.
- **80/20 coverage:** what the browser has, plus the native surface sources and Dawn's `DawnInstanceDescriptor`. Other Dawn-only extensions aren't mapped; see the issues.
- **Out chains:** a method that fills a struct with out chains has an overload per chained struct, such as `adapter.GetLimits(out var limits, out CompatibilityModeLimits compatibility)`. The binding links an empty struct in, as C does, and reads both back.
- **Futures:** each request has an overload that also gives webgpu.h's future (`RequestAdapterAsync(options, out var future)`), for `Instance.WaitAny`. `WaitAny` with a timeout needs the instance feature `InstanceFeatureName.TimedWaitAny`; without it, only a zero timeout works. In the browser, use a zero timeout.

Descriptors get webgpu.h's defaults from `new()` and object initialisers: the same values as webgpu.h's `*_INIT` macros, which a test compares field by field. Like those macros, an enum member that has an `Undefined` value defaults to it, which means "use the default": `new BlendComponent().Operation` is `BlendOperation.Undefined`, which the implementation treats as `Add`. `default(T)` and `new T[n]` skip them, like `= {0}` in C: the elements of `new ColorTargetState[n]` have `WriteMask = None` and draw nothing. Build arrays from `new()` values, for example with collection expressions.

Descriptors that hold spans or strings are `ref struct`s, so `"label"u8`, `stackalloc` and collection expressions need no copies. That also means they can't be stored in a field, captured by a lambda, used as a type argument (`Task<T>`, `List<T>`) or passed to an async method. Build them where you make the call. To prepare one elsewhere, keep your own type with arrays and convert it at the call:

```csharp
record MeshPipeline(byte[] Label, VertexBufferLayout[] Buffers);   // storable: yours

device.CreateRenderPipeline(new RenderPipelineDescriptor
{
    Label = mesh.Label,
    Vertex = new VertexState { Module = module, EntryPoint = "vs"u8, Buffers = mesh.Buffers },
});
```

An optional struct member is `T?`, except when `T` is itself a `ref struct`, which C# can't make nullable. Then the member is a plain `T` with a `HasX` flag that setting it in an initializer sets: `new RenderPipelineDescriptor { Fragment = new FragmentState { ... } }` has `HasFragment == true`.

## Packages

| Package | What it is |
|---|---|
| `Paradise.WebGPU` | The binding (net10.0). No implementation: a library can reference it alone, but an app can't. |
| `Paradise.WebGPU.Native` | Desktop, Android and iOS: Dawn's `webgpu_dawn` shared library for win-x64, linux-x64, linux-arm64, osx-arm64, osx-x64, android-arm64 and android-x64, and its static library for iOS devices and the simulator, which an iOS app's build links in. On Windows, it depends on Microsoft's `Microsoft.Direct3D.DXC` and copies `dxcompiler.dll` and `dxil.dll` next to `webgpu_dawn.dll` in the build and publish output. |
| `Paradise.WebGPU.Browser` | WebAssembly: build files that link emdawnwebgpu, from the same Dawn release, into `dotnet.native.wasm`. Needs .NET 11's `wasm-tools` workload. |

**An app must reference `Paradise.WebGPU.Native` (desktop, Android, iOS) or `Paradise.WebGPU.Browser` (`browser-wasm`).** Both bring in `Paradise.WebGPU`. An app that references only `Paradise.WebGPU` builds, but its first WebGPU call throws `DllNotFoundException` for `webgpu_dawn`. Reference the same version of all three packages; they always ship together. The release notes name the Dawn release they wrap, which is pinned in [`dawn/version.env`](https://github.com/ParadiseEngine/Paradise.WebGPU/blob/main/dawn/version.env).

```csharp
var instance = Wgpu.CreateInstance();
// Requests complete inside ProcessEvents, as promises do in the browser's event loop
var result = await instance.ProcessEventsUntilAsync(instance.RequestAdapterAsync());
if (!result.TryGetValue(out var adapter)) { /* result.Status is Unavailable or Error; result.Message says why */ }

// Desktop only: pump on this thread, without async; false if the request hasn't completed within the timeout
if (instance.TryProcessEventsUntil(adapter.RequestDeviceAsync(), TimeSpan.FromSeconds(5), out var deviceResult)
    && deviceResult.TryGetValue(out var device)) { /* ... */ }
```

`Wgpu` holds webgpu.h's free functions and constants (`wgpuCreateInstance` is `Wgpu.CreateInstance`). Handles keep webgpu.h's names, so in a file that imports both `System` and `Paradise.WebGPU`, `Buffer` is ambiguous with `System.Buffer`. Add `using Buffer = Paradise.WebGPU.Buffer;` to resolve it.

The triangle samples ([`samples/`](https://github.com/ParadiseEngine/Paradise.WebGPU/tree/main/samples)) show the whole path to a frame on a Silk.NET window, on a canvas, and as a viewport inside an Avalonia app (`Triangle.Avalonia`: a `NativeControlHost` whose native child window becomes the surface, next to ordinary Avalonia controls).

## Platforms and known gaps

| Platform | Status |
|---|---|
| Windows x64 | D3D12, compiling shaders with DXC from `Microsoft.Direct3D.DXC`. Needs the VC++ runtime. Dawn's own search doesn't find `vulkan-1.dll` or `d3dcompiler_47.dll` in System32; for the Vulkan backend, pass System32 in `DawnInstanceDescriptor.AdditionalRuntimeSearchPaths` (below). |
| Linux (x64, arm64) | Vulkan on X11 and Wayland. Needs glibc 2.28 or newer (built and linked in manylinux_2_28, like Dawn's own Linux build, with libstdc++ linked in). Dawn's releases have no arm64 Linux build, so this repo builds that one from source (`scripts/build-dawn.sh`). CI runs the desktop sample on Wayland under cage, headless, on both. |
| macOS (arm64, x64) | Metal. A window needs a `CAMetalLayer` for `SurfaceSourceMetalLayer`; the desktop sample makes one through the Objective-C runtime (`samples/Triangle.Desktop/MetalLayer.cs`), and CI runs it in a window on GitHub's macOS runners (on our own Mac, see [Releases and versions](#releases-and-versions)). |
| Android (arm64, x64) | Vulkan, from Android 8 (API 26), Dawn's minimum. 16 KB pages, as Google Play requires. The surface comes from `SurfaceSourceAndroidNativeWindow` (an `ANativeWindow`). CI runs the checks on an Android 14 emulator. |
| iOS (devices, simulator) | Metal, from iOS 15: Dawn's library is built for iOS 14, but .NET for iOS no longer builds apps for less than 15 (its workload for Xcode 27.3). Dawn's static library is linked into the app (force-loaded) and the binding finds its functions in the app's executable. Dawn's xcframework compiles webgpu.h's functions with hidden visibility, so the package ships its libraries with exactly those 279 functions made visible (`scripts/unhide-symbols.py`). CI runs the checks in an iPhone simulator; devices are linked but not run. |
| Browser | emdawnwebgpu from the Dawn release in `dawn/version.env`. The package ships that release's remote port file; on the first build, Emscripten downloads the port from Dawn's GitHub release and checks its SHA-512. The browser tests check every struct layout and enum value against it. |

On desktop, `Wgpu.CreateInstance(descriptor, dawnDescriptor)` chains Dawn's C++-only `DawnInstanceDescriptor`: extra folders for backend libraries, backend validation, and a logging callback for the instance's log. Dawn prepends each search path to a library's file name, so end folders with a separator. Dawn's instance log carries messages such as a backend that fails to load; Dawn writes its other warnings to stderr itself.

```csharp
using var instance = Wgpu.CreateInstance(new InstanceDescriptor(), new DawnInstanceDescriptor
{
    AdditionalRuntimeSearchPaths = [Environment.SystemDirectory + Path.DirectorySeparatorChar],   // Windows: vulkan-1.dll, d3dcompiler_47.dll
    LoggingCallback = (type, message) => logger.Log(type, message),
});
```

In the browser, emdawnwebgpu aborts on `Surface.Present()`: the browser presents when the frame callback returns.

For a browser app, publish with `<RunAOTCompilation>true</RunAOTCompilation>`. Without it, .NET interprets the binding, and each call into WebGPU costs about twice as much. A `Draw` took about 125 ns interpreted and about 60 ns with AOT, measured in headless Chromium on SwiftShader. AOT makes the build slower, so the package leaves the choice to the app.

The build files set `WasmCachePath` to a writable folder, because the emdawnwebgpu port must build into Emscripten's cache, and the SDK's cache is read-only. On Windows, that folder must be on the same drive as the .NET SDK.

## Experimental: NativeAOT-LLVM in the browser

**An experiment, not a supported platform.** A `browser-wasm` app can also be compiled ahead of time with [NativeAOT-LLVM](https://github.com/dotnet/runtimelab/tree/feature/NativeAOT-LLVM), dotnet/runtimelab's experimental compiler, instead of the WebAssembly SDK's Mono runtime. [`browser-aot.yml`](https://github.com/ParadiseEngine/Paradise.WebGPU/blob/main/.github/workflows/browser-aot.yml) builds [`tests/Paradise.WebGPU.Tests.BrowserAot`](https://github.com/ParadiseEngine/Paradise.WebGPU/tree/main/tests/Paradise.WebGPU.Tests.BrowserAot) that way and runs it in headless Chromium, when its own files change, every day at 12:00 UTC (after the day's release run, so on the Dawn release that run moved to), or by hand. It is not part of `ci.yml`, and no release waits for it: a release may break it, and the daily run is what says so.

What works, with the compiler's version 10.0.0-rc.1.26357.1 and Emscripten 4.0.10: every check the browser lane runs (struct layouts and enum values against emdawnwebgpu's `webgpu.h`, marshalling, the offscreen triangle read back, compute, error scopes, device loss, out chains), from project references and from the packages. `Paradise.WebGPU.Browser`'s build files do their part by themselves: the compiler's link step takes the emdawnwebgpu port from the same `EmccFlags`, and the `webgpu_dawn` P/Invokes become direct calls (`DirectPInvoke`).

What an app must do itself (the test project is the example):

- **The compiler.** Target `net10.0` (there is no compiler for .NET 11 yet) and reference `Microsoft.DotNet.ILCompiler.LLVM` and `runtime.<host RID>.Microsoft.DotNet.ILCompiler.LLVM`, in the same version, from the `dotnet-experimental` feed, with `PublishTrimmed`, `SelfContained` and `MSBuildEnableWorkloadResolver=false`, and without `PublishAot`. It runs on linux-x64 and win-x64 hosts, and needs no `wasm-tools` workload.
- **Emscripten, in `EMSDK`, from 4.0.10 to 6.0.9.** The port needs 4.0.10 or newer; the clang of 6.0.10 and newer refuses the compiler's bitcode. 4.0.10, 5.0.7, 6.0.6, 6.0.8 and 6.0.9 passed; 3.1.56 (which the compiler itself is tested with), 6.0.10, 6.0.13 and 7.0.5 failed to build.
- **`<DotNetJsApi>true</DotNetJsApi>`.** It gives the app the compiler's own `dotnet.js`, with `JSImport` and `JSExport`, and an async `Main` whose awaits (the `Task.Delay` in `ProcessEventsUntilAsync` among them) resume from the browser's event loop. Without it, `Main` runs to its end on the page's thread, and an async `Main` blocks there, waiting for requests that only the event loop can complete: the checks stopped at the first one. The page starts it with `(await dotnet.create()).runMain('<assembly name>', [])`; there is no `_framework` folder and no boot manifest.

Not tried: a canvas surface and a frame loop (the web sample), threads, Windows as the build host, and how fast it is.

```bash
git clone --depth 1 https://github.com/emscripten-core/emsdk.git ~/emsdk && ~/emsdk/emsdk install 4.0.10 && ~/emsdk/emsdk activate 4.0.10
EMSDK=~/emsdk dotnet publish tests/Paradise.WebGPU.Tests.BrowserAot -c Release -o artifacts/web/aot
python scripts/verify-web.py artifacts/web/aot tests
```

## Building

```bash
scripts/download-dawn.sh              # Dawn for this platform into artifacts/
scripts/build-natives.sh              # links artifacts/native/<rid>/webgpu_dawn and the test-only layout checker
dotnet run --project tests/Paradise.WebGPU.Tests             # layout check + offscreen triangle readback
dotnet run --project samples/Triangle.Desktop            # the triangle in a window
```

On Windows, the scripts need Git Bash, Python, and Visual Studio's C++ tools. On Linux, they need g++; CI links in a manylinux_2_28 container instead (`MANYLINUX_TAG` in `dawn/version.env`), so the library needs only glibc 2.28. On macOS, they need the Xcode command line tools.

For linux-arm64, `download-dawn.sh` takes Dawn from this repo's prerelease `dawn-<commit>`: Dawn's releases have no arm64 Linux build, so `.github/workflows/dawn.yml` builds it with `scripts/build-dawn.sh` (about an hour) when the pin changes, and publishes it there.

The browser tests and the web sample need `dotnet workload install wasm-tools`. `scripts/verify-web.py` runs them in headless Chromium.

For Android, the scripts link with the Android NDK r27d that Dawn's own Android build uses (`ANDROID_NDK_HOME`). The test runner needs `dotnet workload install android`, and `scripts/run-android-tests.sh` runs it on a device or emulator and reads the result from logcat:

```bash
for rid in android-arm64 android-x64; do RID=$rid scripts/download-dawn.sh && RID=$rid scripts/build-natives.sh; done
dotnet build tests/Paradise.WebGPU.Tests.Android -c Release
scripts/run-android-tests.sh tests/Paradise.WebGPU.Tests.Android/bin/Release/net11.0-android/dev.paradise.webgpu.tests-Signed.apk
```

For iOS (on a Mac with Xcode and `dotnet workload install ios`), `RID=ios-arm64` and `RID=iossimulator` take Dawn's static libraries from the release's xcframework and build the layout checker; `scripts/run-ios-tests.sh` runs the test runner in an iPhone simulator:

```bash
for rid in ios-arm64 iossimulator; do RID=$rid scripts/download-dawn.sh && RID=$rid scripts/build-natives.sh; done
dotnet build tests/Paradise.WebGPU.Tests.iOS -c Release
scripts/run-ios-tests.sh "$(find tests/Paradise.WebGPU.Tests.iOS/bin/Release -name '*.app' -maxdepth 3 | head -1)"
```

## Performance

The binding adds nothing measurable to a call: it costs what a plain `DllImport` of the same Dawn function costs, and a frame allocates no managed memory (a test checks that). Descriptors are marshalled into native memory that each thread reuses, so a call with a descriptor allocates nothing either.

`benchmarks/Paradise.WebGPU.Benchmarks` measures it (BenchmarkDotNet; `dotnet run -c Release --project benchmarks/Paradise.WebGPU.Benchmarks -- --filter '*'`). On Windows 11, an AMD Radeon RX 9070 XT (D3D12) and .NET 10.0.15:

| Call | Binding | `DllImport` | Allocated |
|---|---|---|---|
| `RenderPassEncoder.Draw` | 29.4 ns | 29.3 ns | 0 |
| `SetVertexBuffer` | 31.7 ns | 27.1 ns | 0 |
| `SetBindGroup` with a dynamic offset | 56.9 ns | 55.7 ns | 0 |
| `CreateCommandEncoder` with a label | 148 ns | | 0 |
| `CreateBindGroup` | 208 ns | | 0 |
| A render pass, begun and ended | 1.3 µs | | 0 |
| A frame: 100 draws, a uniform write, a submit | 23 µs | | 0 |
| A request round trip (`OnSubmittedWorkDone`) | 546 ns | | 104 B |

The binding and `DllImport` differ by a few nanoseconds either way between runs. In the browser, publish with AOT (above): a `Draw` took about 125 ns interpreted and about 60 ns with AOT.

## Regenerating and upgrading Dawn

The generator reads `dawn/dawn.json` and writes `src/Paradise.WebGPU/Generated/`, `tests/Shared/LayoutCheck.g.cs` and `native/layout_check.g.c`. CI fails if the committed output differs from a fresh run. That output includes `Generated/PublicApi.g.txt`, the whole generated public API with one line per member, so every API change shows up in review.

```bash
dotnet run --project generator                           # regenerate
dotnet run --project generator -- --manifest api.txt     # also write the 80/20 subset of the public API
```

[`release.yml`](https://github.com/ParadiseEngine/Paradise.WebGPU/blob/main/.github/workflows/release.yml) moves to each new Dawn release by itself (below). The same steps by hand, for a pull request:

1. Update `DAWN_TAG` and `DAWN_COMMIT` in `dawn/version.env`.
2. Fetch `src/dawn/dawn.json` at that commit into `dawn/`, and regenerate.
3. Review the diff of `src/Paradise.WebGPU/Generated/PublicApi.g.txt`.
4. Replace `src/Paradise.WebGPU.Browser/port/emdawnwebgpu.remoteport.py` with the release's `emdawnwebgpu-<tag>.remoteport.py`. CI checks it against `DAWN_TAG`.
5. Run the tests on each platform. The layout check compares every struct size, field offset and enum value (986 of them at Dawn v20261225.195847) with the C compiler's.

## Releases and versions

No person releases this. Every day at 10:30 UTC, [`release.yml`](https://github.com/ParadiseEngine/Paradise.WebGPU/blob/main/.github/workflows/release.yml):

1. **Finds what to release.** When Dawn has a newer release with every archive the build downloads, it moves the pin to it, fetches that release's `dawn.json` and emdawnwebgpu port, regenerates, compiles the binding, and commits the result as a candidate. When there is no newer release but the pin was never released (the first release, or a pin a person moved in a pull request), the candidate is `main` as it is. Otherwise there is nothing to do.
2. **Runs the whole CI on the candidate**, building the packages with the version below.
3. **Releases, if every lane passed** (desktop, Android, iOS and the browser, as upstream requires): fast-forwards `main` to the candidate, tags it with Dawn's own tag, publishes a GitHub release with the three packages attached, and pushes them to nuget.org. The release notes and each package's release notes name the Dawn release it wraps; the GitHub release also lists the public members added and removed, what was checked, and whether the macOS and iOS lanes ran on our own Mac.
4. **If anything failed, publishes nothing** and opens an issue labelled `dawn-bump`. There is one such issue: the next failing run rewrites it (commenting only when what fails is new), and the run that gets a release through closes it. Each run starts again from Dawn's newest release, so a release that could not be taken is skipped once a later one can. To fix a failure, change the generator or the code on `main` through a pull request.

The version is Dawn's ([`scripts/next-version.sh`](https://github.com/ParadiseEngine/Paradise.WebGPU/blob/main/scripts/next-version.sh)):

| | Dawn `v20261225.195847` | Dawn `v20261207.011936` |
|---|---|---|
| The release and its Git tag | `v20261225.195847` | `v20261207.011936` |
| The three packages | `20261225.195847.0` | `20261207.11936.0` |
| A second release of the same Dawn release | tag `v20261225.195847.1`, packages `20261225.195847.1` | tag `v20261207.011936.1`, packages `20261207.11936.1` |
| The assemblies (`AssemblyVersion`) | `2026.1225.1958.47` | `2026.1207.119.36` |

The first two numbers are Dawn's date and time; NuGet writes a version with three numbers and without leading zeros, which is all that differs from Dawn's tag. The third number is ours: 0 for the first release that wraps a Dawn release, then 1, 2, … for a further release of the same one. An assembly version's numbers hold 16 bits each, so the assemblies carry the same date and time cut as year, month and day, hour and minute, second. The three packages always have the same version, and newer is always higher.

The version says which Dawn, not whether the API changed: Dawn changes it without notice, and a release here may add, remove or change members. Each release's notes list the public members added and removed since the one before; read them before updating.

A change that isn't a Dawn release (a fix to the generator, a new hand-written type) goes out with the next Dawn release, usually within a day or two. To release it at once, run `release.yml` by hand on `main` with **publish** and **again** ticked: it releases `main` as it is, as the next release of the Dawn release it wraps.

A run by hand without **publish**, or on any branch but `main`, is a dry run: it does everything on the branch it was started on except the tag, the release and nuget.org, and leaves a draft release with the packages to look at.

nuget.org is reached by [trusted publishing](https://learn.microsoft.com/nuget/nuget-org/trusted-publishing), as ParadiseEngine's other repositories do: no key is stored. It needs the repository variable `NUGET_USER` (the nuget.org user that owns the packages) and a trusted publishing policy on nuget.org for this repository and the workflow file `release.yml`. Without the variable, a release is the tag and the GitHub release only.

**Our own Mac for macOS and iOS.** GitHub drops a job that none of its Macs takes within 15 minutes, and on some days that happens to every job, arm64 or Intel, which would hold every release back. So the macOS and iOS jobs run on ParadiseEngine's own Mac while it is online, and on GitHub's Macs otherwise; `ci.yml`'s first job decides, for releases and for this repository's own pull requests (never a fork's or Dependabot's). The jobs take a minute or so each and wait their turn there, one at a time. It takes three things: the Mac registered as a self-hosted runner of this repository, the repository variable `MAC_RUNNER` with its label, and the secret `RUNNERS_TOKEN`, a fine-grained token for this repository with read-only Administration access, which listing runners needs. Without the variable or the secret, or when the token has expired, everything runs on GitHub's, with a warning. What differs on the Mac:

- **osx-x64 isn't checked on an Intel Mac there.** The Mac is Apple silicon: the library is linked for x86-64 and its tests run as x86-64 under Rosetta, on Apple's GPU. That shows the library links, loads and renders, not how an Intel Mac's graphics driver takes it. GitHub's Intel runner, the fallback, is a real one.
- **No samples in a window.** The Mac's runner is a daemon of an account that isn't logged in: it has Metal, so the layout check and the tests with their offscreen rendering run there, but no window server, so the two steps that show a sample in a window are skipped (the samples still build). They run when the jobs fall back to GitHub's Macs.
- **iOS needs the Xcode the `ios` workload asks for** to be installed on the Mac, for the test runner and its simulator. When .NET's workload moves on to a newer Xcode, the lane fails there until the Mac has it, and with it every release.

A release whose macOS libraries were linked on the Mac says so in its notes. The repository is public, so pull requests from outside must wait for approval before they run (Settings, Actions, "Require approval for all external contributors"): that, not the routing, is what keeps their code off the Mac.

The branches `dawn/v*` are the workflow's candidates: it rewrites and deletes them, so don't work on them. It pushes to `main` itself, so a rule that requires pull requests on `main` must let GitHub Actions through.

## License

MIT, as upstream: Olve.WebGPU is © Oliver Vea ([LICENSE](https://github.com/ParadiseEngine/Paradise.WebGPU/blob/main/LICENSE)), and the changes made here are under the same license. `Paradise.WebGPU.Native` is `MIT AND BSD-3-Clause AND Apache-2.0`, because it also ships Dawn and code that Dawn links in. DXC comes from Microsoft's package, under Microsoft's licenses. See [THIRD_PARTY_NOTICES.md](https://github.com/ParadiseEngine/Paradise.WebGPU/blob/main/THIRD_PARTY_NOTICES.md).
