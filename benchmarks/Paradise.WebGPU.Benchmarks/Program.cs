using BenchmarkDotNet.Running;

// dotnet run -c Release --project benchmarks/Paradise.WebGPU.Benchmarks -- --filter '*'
// CI: -- --filter '*' --job Dry --inProcess
BenchmarkSwitcher.FromAssembly(typeof(Program).Assembly).Run(args);
