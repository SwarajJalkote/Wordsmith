using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;

namespace Wordsmith.Core;

/// <summary>
/// Thread-safe P/Invoke wrapper around `wtw_ffi.dll` matching `crates/wtw-ffi/include/wtw_ffi.h`.
/// All returned JSON strings follow the `{ ok, data, error }` envelope and are freed via `wtw_string_free`.
/// </summary>
public sealed class WtwFFIBridge : IDisposable
{
    private const string DllName = "wtw_ffi";
    private IntPtr _handle;
    private bool _disposed;

    public WtwFFIBridge(string? configDir = null)
    {
        _handle = string.IsNullOrWhiteSpace(configDir)
            ? Native.wtw_engine_new()
            : Native.wtw_engine_new_with_config_dir(ToUtf8NullTerminated(configDir));

        if (_handle == IntPtr.Zero)
        {
            throw new InvalidOperationException("Failed to initialize wtw_ffi EngineHandle.");
        }
    }

    public static string EngineVersion()
    {
        var ptr = Native.wtw_engine_version();
        return ReadAndFreeUtf8(ptr) ?? "unknown";
    }

    public JsonDocument Lint(string text, IEnumerable<string> packIds)
    {
        EnsureAlive();
        var packsJson = JsonSerializer.Serialize(packIds);
        return CallJson(Native.wtw_lint(_handle, ToUtf8NullTerminated(text), ToUtf8NullTerminated(packsJson)));
    }

    public JsonDocument LintForApp(string text, string processName)
    {
        EnsureAlive();
        return CallJson(Native.wtw_lint_for_app(_handle, ToUtf8NullTerminated(text), ToUtf8NullTerminated(processName)));
    }

    public JsonDocument ListPacks()
    {
        EnsureAlive();
        return CallJson(Native.wtw_list_packs(_handle));
    }

    public JsonDocument ListRules(string packId)
    {
        EnsureAlive();
        return CallJson(Native.wtw_list_rules(_handle, ToUtf8NullTerminated(packId)));
    }

    public JsonDocument SetPackEnabled(string packId, bool enabled)
    {
        EnsureAlive();
        return CallJson(Native.wtw_set_pack_enabled(_handle, ToUtf8NullTerminated(packId), enabled));
    }

    public JsonDocument SetRuleEnabled(string ruleId, bool enabled)
    {
        EnsureAlive();
        return CallJson(Native.wtw_set_rule_enabled(_handle, ToUtf8NullTerminated(ruleId), enabled));
    }

    public JsonDocument ImportPackToml(string tomlStr, string source = "custom.toml")
    {
        EnsureAlive();
        return CallJson(Native.wtw_import_pack_toml(_handle, ToUtf8NullTerminated(tomlStr), ToUtf8NullTerminated(source)));
    }

    public JsonDocument GetConfig()
    {
        EnsureAlive();
        return CallJson(Native.wtw_get_config(_handle));
    }

    public JsonDocument SetConfig(string configJson)
    {
        EnsureAlive();
        return CallJson(Native.wtw_set_config(_handle, ToUtf8NullTerminated(configJson)));
    }

    public JsonDocument DictionaryList()
    {
        EnsureAlive();
        return CallJson(Native.wtw_dictionary_list(_handle));
    }

    public JsonDocument DictionaryStats()
    {
        EnsureAlive();
        return CallJson(Native.wtw_dictionary_stats(_handle));
    }

    public JsonDocument DictionaryAdd(string entryJson)
    {
        EnsureAlive();
        return CallJson(Native.wtw_dictionary_add(_handle, ToUtf8NullTerminated(entryJson)));
    }

    public JsonDocument DictionaryRemove(string entryId)
    {
        EnsureAlive();
        return CallJson(Native.wtw_dictionary_remove(_handle, ToUtf8NullTerminated(entryId)));
    }

    public JsonDocument DictionaryExportToml()
    {
        EnsureAlive();
        return CallJson(Native.wtw_dictionary_export_toml(_handle));
    }

    public JsonDocument DictionaryImportToml(string tomlStr)
    {
        EnsureAlive();
        return CallJson(Native.wtw_dictionary_import_toml(_handle, ToUtf8NullTerminated(tomlStr)));
    }

    public JsonDocument DictionaryExportText()
    {
        EnsureAlive();
        return CallJson(Native.wtw_dictionary_export_text(_handle));
    }

    public JsonDocument DictionaryImportText(string text)
    {
        EnsureAlive();
        return CallJson(Native.wtw_dictionary_import_text(_handle, ToUtf8NullTerminated(text)));
    }

    public JsonDocument TelemetrySnapshot(uint topRulesLimit = 6)
    {
        EnsureAlive();
        return CallJson(Native.wtw_telemetry_snapshot(_handle, topRulesLimit));
    }

    public JsonDocument RecordSuggestionShown(ulong count = 1)
    {
        EnsureAlive();
        return CallJson(Native.wtw_record_suggestion_shown(_handle, count));
    }

    public JsonDocument RecordSuggestionAccepted(ulong count = 1)
    {
        EnsureAlive();
        return CallJson(Native.wtw_record_suggestion_accepted(_handle, count));
    }

    public JsonDocument RecordDismissedTerm(string term)
    {
        EnsureAlive();
        return CallJson(Native.wtw_record_dismissed_term(_handle, ToUtf8NullTerminated(term)));
    }

    private void EnsureAlive()
    {
        ObjectDisposedException.ThrowIf(_disposed || _handle == IntPtr.Zero, this);
    }

    private static byte[] ToUtf8NullTerminated(string value)
    {
        var byteCount = Encoding.UTF8.GetByteCount(value);
        var buf = new byte[byteCount + 1];
        Encoding.UTF8.GetBytes(value, buf);
        buf[byteCount] = 0;
        return buf;
    }

    private static string? ReadAndFreeUtf8(IntPtr ptr)
    {
        if (ptr == IntPtr.Zero) return null;
        try
        {
            return Marshal.PtrToStringUTF8(ptr);
        }
        finally
        {
            Native.wtw_string_free(ptr);
        }
    }

    private static JsonDocument CallJson(IntPtr ptr)
    {
        var raw = ReadAndFreeUtf8(ptr)
            ?? throw new InvalidOperationException("wtw_ffi returned a null JSON envelope.");
        var doc = JsonDocument.Parse(raw);
        if (doc.RootElement.TryGetProperty("ok", out var ok) && !ok.GetBoolean())
        {
            var err = doc.RootElement.TryGetProperty("error", out var e) ? e.GetString() : "unknown error";
            doc.Dispose();
            throw new InvalidOperationException($"wtw_ffi error: {err}");
        }
        return doc;
    }

    public void Dispose()
    {
        if (_disposed) return;
        _disposed = true;
        if (_handle != IntPtr.Zero)
        {
            Native.wtw_engine_free(_handle);
            _handle = IntPtr.Zero;
        }
    }

    private static class Native
    {
        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern void wtw_string_free(IntPtr ptr);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_engine_version();

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_engine_new();

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_engine_new_with_config_dir(byte[] configDir);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern void wtw_engine_free(IntPtr handle);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_lint(IntPtr handle, byte[] text, byte[] packIdsJson);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_lint_for_app(IntPtr handle, byte[] text, byte[] bundleId);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_list_packs(IntPtr handle);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_list_rules(IntPtr handle, byte[] packId);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_set_pack_enabled(IntPtr handle, byte[] packId, [MarshalAs(UnmanagedType.I1)] bool enabled);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_set_rule_enabled(IntPtr handle, byte[] ruleId, [MarshalAs(UnmanagedType.I1)] bool enabled);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_import_pack_toml(IntPtr handle, byte[] tomlStr, byte[] source);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_get_config(IntPtr handle);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_set_config(IntPtr handle, byte[] configJson);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_dictionary_list(IntPtr handle);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_dictionary_stats(IntPtr handle);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_dictionary_add(IntPtr handle, byte[] entryJson);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_dictionary_remove(IntPtr handle, byte[] entryId);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_dictionary_export_toml(IntPtr handle);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_dictionary_import_toml(IntPtr handle, byte[] tomlStr);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_dictionary_export_text(IntPtr handle);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_dictionary_import_text(IntPtr handle, byte[] text);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_telemetry_snapshot(IntPtr handle, uint topRulesLimit);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_record_suggestion_shown(IntPtr handle, ulong count);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_record_suggestion_accepted(IntPtr handle, ulong count);

        [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
        internal static extern IntPtr wtw_record_dismissed_term(IntPtr handle, byte[] term);
    }
}
