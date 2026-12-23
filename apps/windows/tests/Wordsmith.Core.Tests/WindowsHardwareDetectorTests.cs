using Wordsmith.Core;
using Xunit;

namespace Wordsmith.Core.Tests;

public sealed class WindowsHardwareDetectorTests
{
    [Fact]
    public void PrefersCudaOverVulkanAndCpu()
    {
        var profile = WindowsHardwareDetector.Detect(hasNvidiaCuda: true, hasVulkan: true, totalMemoryGbOverride: 32);
        Assert.Equal(WindowsAccelerationBackend.Cuda, profile.Backend);
        Assert.Equal(32.0, profile.TotalMemoryGb);
    }

    [Fact]
    public void FallsBackToVulkanThenCpu()
    {
        var vk = WindowsHardwareDetector.Detect(hasNvidiaCuda: false, hasVulkan: true, totalMemoryGbOverride: 16);
        Assert.Equal(WindowsAccelerationBackend.Vulkan, vk.Backend);

        var cpu = WindowsHardwareDetector.Detect(hasNvidiaCuda: false, hasVulkan: false, totalMemoryGbOverride: 16);
        Assert.Equal(WindowsAccelerationBackend.Cpu, cpu.Backend);
    }
}
