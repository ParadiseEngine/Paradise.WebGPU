using System.Runtime.InteropServices.JavaScript;
using System.Runtime.Versioning;
using Paradise.WebGPU.Tests;

// EXPERIMENTAL: the same checks as Paradise.WebGPU.Tests.Browser, compiled with NativeAOT-LLVM.
// The log goes through a JSImport and the result is also read through a JSExport, so both directions of this
// compiler's JavaScript interop are part of what passes (wwwroot/main.js).
[SupportedOSPlatform("browser")]
public static partial class Runner
{
    private static int _failures = -1;

    public static async Task<int> Main()
    {
        var failures = await Checks.RunAsync(Log, dawnLayout: null);

        try
        {
            var (status, message, userdata) = await ByValueCallback.MapThenUnmapAsync(Log);
            Log($"callback with a struct by value: {status}: {message}, userdata {(userdata ? "intact" : "wrong")}");
            failures += status == Paradise.WebGPU.MapAsyncStatus.Aborted && message.Length > 0 && userdata ? 0 : 1;
        }
        catch (InvalidOperationException e)
        {
            Log(e.Message);
            failures++;
        }

        Log(failures == 0 ? "PASS" : $"FAIL ({failures})");
        _failures = failures;
        return failures;
    }

    [JSImport("globalThis.paradiseLog")]
    private static partial void Log(string line);

    /// <summary>The number of failed checks, or -1 while they run.</summary>
    [JSExport]
    public static int Failures() => _failures;
}
