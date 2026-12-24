using System.Runtime.InteropServices;

namespace Wordsmith.Core;

public enum WindowsAccelerationBackend
{
    Cpu,
    Vulkan,
    Cuda,
}

public sealed record WindowsHardwareProfile(
    string Architecture,
    int LogicalCores,
    double TotalMemoryGb,
    WindowsAccelerationBackend Backend,
    string GpuName);

/// <summary>
/// Detects CPU architecture, memory, and preferred local LLM acceleration backend
/// (CUDA → Vulkan → CPU) without sending any network requests.
/// </summary>
public static class WindowsHardwareDetector
{
    public static WindowsHardwareProfile Detect(
        bool hasNvidiaCuda = false,
        bool hasVulkan = false,
        string? gpuName = null,
        double? totalMemoryGbOverride = null)
    {
        var arch = RuntimeInformation.OSArchitecture.ToString();
        var cores = Environment.ProcessorCount;
        var memGb = totalMemoryGbOverride ?? EstimateMemoryGb();

        var backend = hasNvidiaCuda
            ? WindowsAccelerationBackend.Cuda
            : hasVulkan
                ? WindowsAccelerationBackend.Vulkan
                : WindowsAccelerationBackend.Cpu;

        var label = gpuName ?? backend switch
        {
            WindowsAccelerationBackend.Cuda => "NVIDIA GPU (CUDA)",
            WindowsAccelerationBackend.Vulkan => "Vulkan-compatible GPU",
            _ => "CPU Runtime",
        };

        return new WindowsHardwareProfile(arch, cores, Math.Round(memGb, 1), backend, label);
    }

    /// <summary>
    /// Probes Windows runtime libraries (`nvcuda.dll`, `vulkan-1.dll`) safely offline
    /// without making any network calls or launching subprocesses.
    /// </summary>
    public static WindowsHardwareProfile DetectNative()
    {
        if (OperatingSystem.IsWindows())
        {
            var hasCuda = CanLoadLibrary("nvcuda.dll");
            var hasVulkan = CanLoadLibrary("vulkan-1.dll");
            return Detect(hasNvidiaCuda: hasCuda, hasVulkan: hasVulkan);
        }
        return Detect();
    }

    private static bool CanLoadLibrary(string dllName)
    {
        try
        {
            if (NativeLibrary.TryLoad(dllName, out var handle))
            {
                NativeLibrary.Free(handle);
                return true;
            }
        }
        catch { }
        return false;
    }

    private static double EstimateMemoryGb()
    {
        var info = GC.GetGCMemoryInfo();
        return info.TotalAvailableMemoryBytes / (1024d * 1024d * 1024d);
    }
}
