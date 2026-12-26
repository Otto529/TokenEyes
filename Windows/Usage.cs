global using System;
global using System.Collections.Generic;
global using System.IO;
global using System.Linq;
using System.Runtime.InteropServices;
using System.Text.Json;

namespace TokenEyes;

readonly record struct Tokens(long Input, long Output, long Total)
{
    public static Tokens operator +(Tokens a, Tokens b) =>
        new(a.Input + b.Input, a.Output + b.Output, a.Total + b.Total);
    public string Detail => $"合计 {Total:N0} Tokens\n输入 {Input:N0} · 输出 {Output:N0}";
}

record Entry(DateTime Day, string Project, string Model, Tokens Count);
record Limit(long Minutes, double Used, DateTime? Reset);

static class Core
{
    const string Library = "tokeneyes_core";

    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.AssemblyDirectory | DllImportSearchPath.System32)]
    internal static extern IntPtr tokeneyes_read([MarshalAs(UnmanagedType.LPUTF8Str)] string request);

    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.AssemblyDirectory | DllImportSearchPath.System32)]
    internal static extern void tokeneyes_free(IntPtr result);

    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.AssemblyDirectory | DllImportSearchPath.System32)]
    internal static extern int tokeneyes_update_available(
        [MarshalAs(UnmanagedType.LPUTF8Str)] string current,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string latest);
}

class Usage
{
    public List<Entry> Rows = new();
    public List<Limit> Limits = new();
    public DateTime Snapshot;
    public string Account = "本机 Codex", Plan = "";
    public bool Partial;

    record Day(Dictionary<string, Dictionary<string, Tokens>> Models);
    record Window(double UsedPercent, long? WindowDurationMins, double? ResetsAt);
    record Quota(string? PlanType, Window? Primary, Window? Secondary);
    record Result(string? Email, string? PlanType, Dictionary<DateOnly, Day> Days, bool Incomplete, JsonElement[]? LogLimits);
    static readonly JsonSerializerOptions Json = new() { PropertyNamingPolicy = JsonNamingPolicy.CamelCase };
    static readonly string[] Sources = ["codex", "gemini", "claude", "workbuddy"];

    internal static string PlanName(string? raw)
    {
        var name = raw?.Trim().ToLowerInvariant().Replace("_", "").Replace("-", "")
            .Replace(" ", "").Replace("$", "").Replace("×", "x");
        return name switch
        {
            null or "" or "unknown" => "",
            "pro100" or "pro10x" => "Pro10×",
            "pro200" or "pro20x" => "Pro20×",
            "pro500" or "pro50x" => "Pro50×",
            _ => char.ToUpperInvariant(name[0]) + name[1..]
        };
    }

    public static Usage Read(int source, string home)
    {
        // No CLI path: keep the Windows dashboard local-only for usage and quota snapshots.
        var request = JsonSerializer.Serialize(new { source = Sources[source], home });
        var ptr = Core.tokeneyes_read(request);
        if (ptr == IntPtr.Zero) throw new InvalidDataException();
        Result result;
        try
        {
            result = JsonSerializer.Deserialize<Result>(Marshal.PtrToStringUTF8(ptr)!, Json)
                ?? throw new InvalidDataException();
        }
        finally { Core.tokeneyes_free(ptr); }

        var usage = new Usage { Partial = result.Incomplete, Account = result.Email ?? "本机 Codex",
            Plan = PlanName(result.PlanType) };
        foreach (var (day, values) in result.Days)
            foreach (var (project, models) in values.Models)
                foreach (var (model, tokens) in models)
                    usage.Rows.Add(new(day.ToDateTime(TimeOnly.MinValue), project, model, tokens));

        if (result.LogLimits is [var stamp, var limits] && limits.Deserialize<Quota>(Json) is Quota quota)
        {
            usage.Snapshot = DateTimeOffset.FromUnixTimeSeconds(stamp.GetInt64()).LocalDateTime;
            var logged = PlanName(quota.PlanType);
            if (usage.Plan == "" || (usage.Plan == "Pro" && logged is "Pro10×" or "Pro20×" or "Pro50×"))
                usage.Plan = logged;
            foreach (var w in new[] { quota.Primary, quota.Secondary })
                if (w != null)
                    usage.Limits.Add(new(w.WindowDurationMins ?? 0, w.UsedPercent,
                        w.ResetsAt is double t ? DateTimeOffset.FromUnixTimeSeconds((long)t).LocalDateTime : null));
        }
        return usage;
    }
}
