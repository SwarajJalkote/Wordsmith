using System.Runtime.InteropServices;
using System.Text;

namespace Wordsmith.Core;

public interface IByokSecretStore
{
    void SetKey(string provider, string secret);
    string? GetKey(string provider);
    bool DeleteKey(string provider);
    bool HasKey(string provider) => !string.IsNullOrEmpty(GetKey(provider));
}

public static class ByokSecretKeys
{
    public const string ServicePrefix = "Wordsmith/byok";

    public static string TargetName(string provider)
    {
        var clean = (provider ?? string.Empty).Trim().ToLowerInvariant();
        if (string.IsNullOrEmpty(clean) || clean.Any(c => !char.IsLetterOrDigit(c) && c is not '_' and not '-'))
        {
            throw new ArgumentException($"Invalid BYOK provider identifier: '{provider}'.", nameof(provider));
        }
        return $"{ServicePrefix}/{clean}";
    }
}

/// <summary>
/// Cross-platform in-memory secret store used for unit tests and non-Windows hosts.
/// </summary>
public sealed class InMemoryByokSecretStore : IByokSecretStore
{
    private readonly Dictionary<string, string> _secrets = new(StringComparer.Ordinal);

    public void SetKey(string provider, string secret)
    {
        var target = ByokSecretKeys.TargetName(provider);
        if (string.IsNullOrEmpty(secret))
        {
            _secrets.Remove(target);
            return;
        }
        _secrets[target] = secret;
    }

    public string? GetKey(string provider)
    {
        var target = ByokSecretKeys.TargetName(provider);
        return _secrets.TryGetValue(target, out var val) ? val : null;
    }

    public bool DeleteKey(string provider) => _secrets.Remove(ByokSecretKeys.TargetName(provider));
}

/// <summary>
/// Windows Credential Manager (`advapi32.dll`) generic credential store.
/// Uses `CRED_PERSIST_LOCAL_MACHINE` so API keys never leave this PC and are never written to config files.
/// </summary>
public sealed class WindowsCredentialStore : IByokSecretStore
{
    private const uint CRED_TYPE_GENERIC = 1;
    private const uint CRED_PERSIST_LOCAL_MACHINE = 2;

    public void SetKey(string provider, string secret)
    {
        EnsureWindows();
        var target = ByokSecretKeys.TargetName(provider);
        if (string.IsNullOrEmpty(secret))
        {
            DeleteKey(provider);
            return;
        }

        var blobBytes = Encoding.UTF8.GetBytes(secret);
        var blobPtr = Marshal.AllocHGlobal(blobBytes.Length);
        try
        {
            Marshal.Copy(blobBytes, 0, blobPtr, blobBytes.Length);
            var cred = new CREDENTIALW
            {
                Type = CRED_TYPE_GENERIC,
                TargetName = target,
                Comment = "Wordsmith optional BYOK API key (local-only)",
                CredentialBlobSize = (uint)blobBytes.Length,
                CredentialBlob = blobPtr,
                Persist = CRED_PERSIST_LOCAL_MACHINE,
                UserName = "wordsmith",
            };
            if (!CredWriteW(ref cred, 0))
            {
                throw new InvalidOperationException($"Windows Credential Manager write failed (Win32 error {Marshal.GetLastWin32Error()}).");
            }
        }
        finally
        {
            // Zero plaintext bytes before freeing unmanaged memory.
            for (var i = 0; i < blobBytes.Length; i++)
            {
                Marshal.WriteByte(blobPtr, i, 0);
            }
            Marshal.FreeHGlobal(blobPtr);
            Array.Clear(blobBytes, 0, blobBytes.Length);
        }
    }

    public string? GetKey(string provider)
    {
        EnsureWindows();
        var target = ByokSecretKeys.TargetName(provider);
        if (!CredReadW(target, CRED_TYPE_GENERIC, 0, out var credPtr))
        {
            return null;
        }
        try
        {
            var cred = Marshal.PtrToStructure<CREDENTIALW>(credPtr);
            if (cred.CredentialBlob == IntPtr.Zero || cred.CredentialBlobSize == 0)
            {
                return null;
            }
            var bytes = new byte[cred.CredentialBlobSize];
            Marshal.Copy(cred.CredentialBlob, bytes, 0, bytes.Length);
            try
            {
                return Encoding.UTF8.GetString(bytes);
            }
            finally
            {
                Array.Clear(bytes, 0, bytes.Length);
            }
        }
        finally
        {
            CredFree(credPtr);
        }
    }

    public bool DeleteKey(string provider)
    {
        EnsureWindows();
        var target = ByokSecretKeys.TargetName(provider);
        return CredDeleteW(target, CRED_TYPE_GENERIC, 0);
    }

    private static void EnsureWindows()
    {
        if (!OperatingSystem.IsWindows())
        {
            throw new PlatformNotSupportedException("Windows Credential Manager is only available on Windows.");
        }
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct CREDENTIALW
    {
        public uint Flags;
        public uint Type;
        public string TargetName;
        public string? Comment;
        public System.Runtime.InteropServices.ComTypes.FILETIME LastWritten;
        public uint CredentialBlobSize;
        public nint CredentialBlob;
        public uint Persist;
        public uint AttributeCount;
        public nint Attributes;
        public string? TargetAlias;
        public string? UserName;
    }

    [DllImport("advapi32.dll", EntryPoint = "CredWriteW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CredWriteW(ref CREDENTIALW userCredential, uint flags);

    [DllImport("advapi32.dll", EntryPoint = "CredReadW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CredReadW(string target, uint type, uint reservedFlag, out nint credentialPtr);

    [DllImport("advapi32.dll", EntryPoint = "CredDeleteW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CredDeleteW(string target, uint type, uint flags);

    [DllImport("advapi32.dll", EntryPoint = "CredFree")]
    private static extern void CredFree(nint cred);
}
