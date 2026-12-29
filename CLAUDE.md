# Paradise.WebGPU for agents

A faithful C# mapping of WebGPU, generated from Dawn's `dawn.json`. ParadiseEngine's fork of OliverVea/Olve.WebGPU: the README says what differs, and describes the packages, platforms, known gaps, releases and versions.

## Layout

- `generator/`: reads `dawn/dawn.json`. `Model.cs` parses it, `Raw.cs` writes the C ABI (structs, enums, P/Invokes), and `Api.cs` writes the C# layer (handles, descriptors, marshalling, callbacks).
- `src/Paradise.WebGPU/`: the binding. `Generated/` is generator output, so never edit it by hand; `Generated/PublicApi.g.txt` is the generated public API, so an API change shows as its diff. `Instance.cs`, `Native/Interop.cs` and `DawnInstanceDescriptor.cs` (Dawn's C++-only struct, desktop only) are hand-written.
- `src/Paradise.WebGPU.Native/`, `src/Paradise.WebGPU.Browser/`: packaging only. The Native package packs `artifacts/native/<rid>/`. The Browser package ships `buildTransitive` files, the empty `webgpu_dawn.c` module, and the pinned release's emdawnwebgpu remote port (`port/`).
- `native/`: the layout checker: struct layouts and enum values (`layout_check.g.c`), webgpu.h's `*_INIT` defaults (`init_check.g.c`), and the C++ layout of `DawnInstanceDescriptor` (`dawn_layout_check.cpp`, desktop only). `tests/Shared/`: code shared by the desktop tests and the browser tests, including the generated `MarshalCheck.g.cs` (generator/Check.cs), which checks every field ToNative writes and FromNative reads.
- `benchmarks/`: BenchmarkDotNet, run off-cadence (locally or on a GPU machine).
- `dawn/version.env`: the Dawn pin, the exact `Microsoft.Direct3D.DXC` version, and the manylinux_2_28 image Linux natives are linked in. Scripts, CI and package metadata read it.
- Dawn's releases have no linux-arm64 build: `.github/workflows/dawn.yml` (ci.yml's first job) builds it from source with `scripts/build-dawn.sh` when the pin changes and publishes it on this repo's prerelease `dawn-<commit>`. `release.yml` moves the pin to each new Dawn release daily, runs the whole of `ci.yml` on that candidate (branch `dawn/<tag>`, which it rewrites and deletes) and, if every lane passes, fast-forwards `main`, tags and publishes. `scripts/next-version.sh` is the version rule: Dawn's own, `20261225.195847.0` for Dawn `v20261225.195847` (tag `v20261225.195847`), and `.1`, `.2`, … for a further release of the same Dawn release. `Directory.Build.props` cuts it into an assembly version, whose numbers hold 16 bits. A failure publishes nothing and opens or rewrites the one issue labelled `dawn-bump`.
- `src/Paradise.WebGPU.Native/buildTransitive/`: copies DXC next to `webgpu_dawn.dll` for package consumers. `build/ProjectNatives.targets` does the same for this repo's tests and samples, and also copies `artifacts/native`.

## Commands

```bash
scripts/download-dawn.sh && scripts/build-natives.sh       # natives into artifacts/ (Windows: Git Bash; set PYTHON if python3 isn't a real Python)
dotnet run --project generator                             # regenerate; commit the output
dotnet run --project tests/Paradise.WebGPU.Tests               # layout, marshalling and defaults checks, flows, offscreen readback
dotnet publish tests/Paradise.WebGPU.Tests.Browser -c Release -o artifacts/web/tests      # needs the wasm-tools workload
python scripts/verify-web.py artifacts/web/tests/wwwroot tests                        # (Windows: add --channel chrome)
dotnet run -c Release --project benchmarks/Paradise.WebGPU.Benchmarks -- --filter '*'   # benchmarks
docker run --rm -v "$PWD:/w" -w /w -e RID=linux-arm64 quay.io/pypa/manylinux_2_28_aarch64:<MANYLINUX_TAG> scripts/build-dawn.sh   # Dawn from source (CI: dawn.yml)
RID=android-x64 scripts/build-natives.sh                    # Android natives (ANDROID_NDK_HOME: NDK r27d); also android-arm64
scripts/run-android-tests.sh <apk>                         # tests/Paradise.WebGPU.Tests.Android on a device or emulator; PASS/FAIL from logcat
scripts/run-ios-tests.sh <app>                             # tests/Paradise.WebGPU.Tests.iOS in an iPhone simulator (Mac only; RID=ios-arm64/iossimulator natives)
```

`-p:NativeSource=package` builds the tests and the web sample against `artifacts/packages` (pack with `-p:Version=<v>` and pass the same version), instead of the projects and `artifacts/native`.

## Publishing

- Every change by a person or an agent goes through a pull request, opened as a draft at the first commit and made ready when its checks pass. The repository's owner merges: never push to `main`, merge, or queue an automatic merge yourself. (Upstream let agents push to `main`; this fork doesn't.)
- The one exception is `release.yml`'s own commits: the Dawn bump it fast-forwards `main` to after the whole CI passed on it.
- Never publish by hand, and never from a branch: no `dotnet nuget push`, no `v*` tag, no GitHub release. A version under a package id can't be taken back from nuget.org. To try the release flow, run `release.yml` on your branch (a dry run: it leaves a draft release, and can't tag or reach nuget.org from there).
- No change needs a version of its own: a release's version is Dawn's (`scripts/next-version.sh`). What a release adds to or removes from the public API is in its notes, from `Generated/PublicApi.g.txt`.

## Rules

- The binding stays faithful to `webgpu.h`: no safety layer, ownership tracking or helper abstractions. Change what the generator emits, not the generated files.
- Callers need no `unsafe`. Tests and samples build with `AllowUnsafeBlocks=false`; only the web sample enables it, for the JSExport generator's output.
- Generated files use LF. CI regenerates on Linux and fails on any diff.
- A change to the C side of the layout checker must build on all three platforms: Windows exports its functions explicitly (`scripts/build-natives-windows.cmd`).
- `release.yml` is the only thing that tags `v*` and pushes to nuget.org, and only from the default branch (scheduled, or by hand with publish ticked). The `dawn-<commit>` prereleases are Dawn's source builds for linux-arm64, not package releases.
- The macOS and iOS jobs run on ParadiseEngine's own Mac while it is online (`ci.yml`'s `mac` job; README, "Our own Mac"), a machine that stays, as an account with no sudo and no window: don't count on an empty home folder, NuGet cache or workspace there, leave nothing behind that the next run would trip on (a simulator left running, a server), and give a step that could hang a time limit. It is Apple silicon: osx-x64 is linked with `-arch x86_64` and tested under Rosetta with an x64 .NET kept in `~/.dotnet-x64`. Don't route another job there without the owner's word.
- Every lane decides a release: desktop (win-x64, linux-x64, linux-arm64, osx-arm64, osx-x64), Android, iOS and the browser. One that fails holds every release back until it is fixed, so fix it, and never make it pass by skipping or removing it without the owner's word.
- `tests/Paradise.WebGPU.Tests.BrowserAot` and `.github/workflows/browser-aot.yml` are an experiment: the browser checks compiled with NativeAOT-LLVM (README, "Experimental: NativeAOT-LLVM in the browser"). Keep them out of the solution, out of `ci.yml` and out of what `release.yml` waits for; what `Paradise.WebGPU.Browser`'s build files add for that compiler must stay inert under the WebAssembly SDK.
- Wanted next, so don't design them out: Dawn's `DawnTogglesDescriptor` and `DawnCacheDeviceDescriptor` (hand-written chained structs like `DawnInstanceDescriptor`, with their C++ layout checked the same way), and a win-arm64 library (a RID in `scripts/common.sh`, the CI matrices and `NativeRids`; Dawn's releases have no Windows arm64 archive, so it would be a source build in `dawn.yml`, like linux-arm64).
