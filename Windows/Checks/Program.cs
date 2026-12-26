using TokenEyes;

if (args.Contains("--local"))
{
    var data=Usage.Read(0,Environment.GetFolderPath(Environment.SpecialFolder.UserProfile));
    Console.WriteLine($"Has usage: {data.Rows.Any()}, limits: {data.Limits.Any()}, partial: {data.Partial}");
    return;
}
var root=Directory.CreateTempSubdirectory();
try
{
    void Write(string file,string content)
    {
        var path=Path.Combine(root.FullName,file);
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        File.WriteAllText(path,content);
    }
    var claims = """{"email":"test@example.org","https://api.openai.com/auth":{"chatgpt_user_id":"user","chatgpt_plan_type":"plus"}}""";
    var body = Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes(claims)).TrimEnd('=').Replace('+','-').Replace('/','_');
    Write(".codex/auth.json",System.Text.Json.JsonSerializer.Serialize(new { tokens = new { account_id="a", id_token="x."+body+".x" }}));
    const string meta = """{"type":"session_meta","payload":{"id":"one","creator_account_id":"a","creator_user_id":"user","cwd":"项目"}}""";
    if (args.Contains("--bench"))
    {
        var file=Path.Combine(root.FullName,".codex/sessions/log.jsonl");
        Directory.CreateDirectory(Path.GetDirectoryName(file)!);
        using (var writer = File.CreateText(file))
        {
            writer.WriteLine(meta);
            for (int i=1; i<=10000; i++)
                writer.WriteLine("""{"type":"event_msg","timestamp":"2026-01-01T01:00:00Z","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":N,"output_tokens":N,"total_tokens":T}}}}""".Replace("N",i.ToString()).Replace(":T}",":"+(2*i)+"}"));
        }
        var process=System.Diagnostics.Process.GetCurrentProcess();
        var cpu=process.TotalProcessorTime;
        for(int n=0;n<10;n++)
        {
            var result=Usage.Read(0,root.FullName);
            if(result.Rows.Sum(r=>r.Count.Total)!=20000 || result.Partial) throw new Exception("benchmark totals");
        }
        process.Refresh();
        Console.WriteLine($"CPU {(process.TotalProcessorTime-cpu).TotalMilliseconds:F0}ms, peak working set {process.PeakWorkingSet64/1048576.0:F1} MiB");
        return;
    }
    var events="""
    {"type":"turn_context","payload":{"model":"x"}}
    {"type":"event_msg","timestamp":"2026-01-01T01:00:00Z","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":10,"output_tokens":5,"total_tokens":15}}}}
    {"type":"event_msg","timestamp":"2026-01-01T01:01:00Z","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":10,"output_tokens":5,"total_tokens":15}}}}
    {"type":"turn_context","payload":{"model":"y"}}
    {"type":"event_msg","timestamp":"2026-01-02T01:02:00Z","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":20,"output_tokens":6,"total_tokens":26}},"rate_limits":{"primary":{"used_percent":25,"window_minutes":300}}}}
    """;
    events=meta+"\n"+events;
    Write(".codex/sessions/log.jsonl",events);
    Write(".codex/archived_sessions/other.jsonl",events.Replace("\"a\"","\"b\""));
    var data=Usage.Read(0,root.FullName);
    if (data.Plan!="Plus" || Usage.PlanName("pro")!="Pro" || Usage.PlanName("pro_100")!="Pro10×" ||
        Usage.PlanName("Pro $200")!="Pro20×" || Usage.PlanName("pro-500")!="Pro50×" ||
        Usage.PlanName("pro_20x")!="Pro20×") throw new Exception("Plan");
    if (data.Partial || data.Rows.Count!=2 || data.Rows[1].Model!="y" || data.Rows[1].Count!=new Tokens(10,1,11) || data.Limits.Single().Used!=25) throw new Exception("Codex");
    var message="""{"timestamp":"2026-01-01T01:00:00Z","type":"assistant","message":{"id":"m","usage":{"input_tokens":4,"cache_read_input_tokens":7,"output_tokens":3}}}""";
    Write(".claude/projects/p/data.jsonl",message+"\n"+message+"\n{");
    data=Usage.Read(2,root.FullName);
    if (!data.Partial || data.Rows.Single().Count.Total!=14) throw new Exception("Claude");
    Write(".gemini/antigravity/brain/demo/.system_generated/logs/transcript.jsonl","""{"type":"PLANNER_RESPONSE","created_at":"2026-01-01T01:00:00Z","model":"gemini","input_tokens":8,"output_tokens":4}""");
    if(Usage.Read(1,root.FullName).Rows.Single().Count!=new Tokens(8,4,12)) throw new Exception("Gemini");
    Write(".workbuddy/projects/p/data.jsonl","""{"type":"message","role":"assistant","id":"m","timestamp":1767268800000,"providerData":{"usage":{"inputTokens":11,"outputTokens":3,"totalTokens":14}}}""");
    if(Usage.Read(3,root.FullName).Rows.Single().Count.Total!=14) throw new Exception("WorkBuddy");
    Console.WriteLine("Passed");
}
finally { root.Delete(true); }
