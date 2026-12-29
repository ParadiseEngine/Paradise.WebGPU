using Paradise.WebGPU.Tests;

var failures = await Checks.RunAsync(Console.WriteLine, dawnLayout: null);
Console.WriteLine(failures == 0 ? "PASS" : $"FAIL ({failures})");
return failures;
