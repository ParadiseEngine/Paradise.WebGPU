using System.Runtime.InteropServices;
using Paradise.WebGPU;
using Paradise.WebGPU.Native;
using Buffer = Paradise.WebGPU.Buffer;

namespace Paradise.WebGPU.Tests;

/// <summary>
/// The binding gives the browser callbacks of their own, which take a struct argument (the message's string view) as a
/// pointer: the Mono runtime's entry needs that. This asks whether NativeAOT-LLVM does too, by registering a callback
/// with the desktop signature, the struct by value, through the raw P/Invoke: the same aborted map as <see cref="AbortedMap"/>.
/// </summary>
internal static class ByValueCallback
{
    private static readonly nint Userdata1 = 0x1234_5678;
    private static readonly nint Userdata2 = 0x0BAD_CAFE;

    private static bool _called;
    private static MapAsyncStatus _status;
    private static string _message = "";
    private static bool _userdata;

    [UnmanagedCallersOnly]
    private static unsafe void OnMap(MapAsyncStatus status, WGPUStringView message, void* userdata1, void* userdata2)
    {
        _status = status;
        _message = Interop.ToManaged(message);
        _userdata = (nint)userdata1 == Userdata1 && (nint)userdata2 == Userdata2;
        _called = true;
    }

    private static unsafe void MapThenUnmap(Buffer buffer)
    {
        _ = Interop.wgpuBufferMapAsync(buffer.Handle, MapMode.Read, 0, 16, new WGPUBufferMapCallbackInfo
        {
            Mode = CallbackMode.AllowProcessEvents,
            Callback = (nint)(delegate* unmanaged<MapAsyncStatus, WGPUStringView, void*, void*, void>)&OnMap,
            Userdata1 = (void*)Userdata1,
            Userdata2 = (void*)Userdata2,
        });
        buffer.Unmap();
    }

    public static async Task<(MapAsyncStatus Status, string Message, bool Userdata)> MapThenUnmapAsync(Action<string> log)
    {
        using var instance = Wgpu.CreateInstance();
        using var adapter = await OffscreenTriangle.RequestAdapterAsync(instance, log);
        var deviceResult = await instance.ProcessEventsUntilAsync(adapter.RequestDeviceAsync());
        if (!deviceResult.TryGetValue(out var device))
        {
            throw new InvalidOperationException($"Error while requesting a WebGPU device ({deviceResult.Status}): {deviceResult.Message}");
        }

        using var buffer = device.CreateBuffer(new BufferDescriptor { Usage = BufferUsage.MapRead | BufferUsage.CopyDst, Size = 16 });
        MapThenUnmap(buffer);
        for (var i = 0; i < 1000 && !_called; i++)
        {
            instance.ProcessEvents();
            await Task.Delay(1);
        }

        device.Destroy();
        device.Dispose();
        if (!_called)
        {
            throw new InvalidOperationException("the callback with a struct by value was never called");
        }

        return (_status, _message, _userdata);
    }
}
