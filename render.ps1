# Render a page that exposes window.render(t) to MP4. Needs only Chrome/Edge and ffmpeg.
#   .\render.ps1 -Page demo\index.html -Out demo\out.mp4 -Seconds 9
#   .\render.ps1 -Page demo\index.html -Out demo\check.jpg -Check "0,0.8,2,3.5,5,6.5,8,8.9"
# -Check renders only those seconds into one contact sheet. Do this before every full render.
param(
  [Parameter(Mandatory=$true)][string]$Page,
  [Parameter(Mandatory=$true)][string]$Out,
  [double]$Seconds = 9, [int]$Fps = 30, [int]$Width = 1080, [int]$Height = 1440,
  [int]$Workers = 3, [string]$Check = "", [string]$Audio = ""
)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
$Page = (Resolve-Path $Page).Path
$Out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
$chrome = @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
  "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $chrome) { throw "Chrome or Edge not found" }
if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) { throw "ffmpeg not found" }

Add-Type -ReferencedAssemblies System.Web.Extensions -TypeDefinition @'
using System; using System.Collections.Generic; using System.Diagnostics; using System.IO; using System.Net;
using System.Net.WebSockets; using System.Text; using System.Threading; using System.Threading.Tasks; using System.Web.Script.Serialization;
public class PageRenderer {
  ClientWebSocket ws = new ClientWebSocket(); int id = 0;
  static JavaScriptSerializer J() { var j = new JavaScriptSerializer(); j.MaxJsonLength = int.MaxValue; return j; }
  Dictionary<string,object> Send(string method, object prm) {
    int my = ++id;
    var msg = new Dictionary<string,object>(); msg["id"] = my; msg["method"] = method; msg["params"] = prm;
    var cts = new CancellationTokenSource(30000);
    ws.SendAsync(new ArraySegment<byte>(Encoding.UTF8.GetBytes(J().Serialize(msg))), WebSocketMessageType.Text, true, cts.Token).GetAwaiter().GetResult();
    var buf = new byte[1 << 16];
    while (true) {
      var ms = new MemoryStream(); WebSocketReceiveResult r;
      do { r = ws.ReceiveAsync(new ArraySegment<byte>(buf), cts.Token).GetAwaiter().GetResult(); ms.Write(buf, 0, r.Count); } while (!r.EndOfMessage);
      var d = (Dictionary<string,object>)J().DeserializeObject(Encoding.UTF8.GetString(ms.ToArray()));
      if (d.ContainsKey("id") && Convert.ToInt32(d["id"]) == my) {
        if (d.ContainsKey("error")) throw new Exception(method + ": " + J().Serialize(d["error"]));
        return (Dictionary<string,object>)d["result"];
      }
    }
  }
  object Eval(string js) {
    var p = new Dictionary<string,object>(); p["expression"] = js; p["awaitPromise"] = true; p["returnByValue"] = true;
    var r = Send("Runtime.evaluate", p);
    if (r.ContainsKey("exceptionDetails")) throw new Exception("Page error: " + J().Serialize(r["exceptionDetails"]));
    var o = (Dictionary<string,object>)r["result"]; return o.ContainsKey("value") ? o["value"] : null;
  }
  static void Work(string chrome, string url, string dir, int w, int h, int[] idx, string[] times) {
    string prof = Path.Combine(Path.GetTempPath(), "render_" + Guid.NewGuid().ToString("N"));
    var psi = new ProcessStartInfo(chrome, "--headless=new --remote-debugging-port=0 --allow-file-access-from-files --hide-scrollbars --mute-audio --no-first-run --user-data-dir=\"" + prof + "\" about:blank");
    psi.UseShellExecute = false; psi.CreateNoWindow = true;
    var proc = Process.Start(psi); var me = new PageRenderer();
    try {
      string pf = Path.Combine(prof, "DevToolsActivePort"); int n = 0; string port = null;
      while (port == null) {
        try { var L = File.ReadAllLines(pf); if (L.Length > 0) port = L[0]; } catch (IOException) { } catch (UnauthorizedAccessException) { }
        if (port == null) { if (++n > 200) throw new Exception("Chrome did not start"); Thread.Sleep(100); }
      }
      string wsUrl = null;
      using (var wc = new WebClient()) foreach (Dictionary<string,object> t in (object[])J().DeserializeObject(wc.DownloadString("http://127.0.0.1:" + port + "/json")))
        if ((string)t["type"] == "page") wsUrl = (string)t["webSocketDebuggerUrl"];
      me.ws.ConnectAsync(new Uri(wsUrl), CancellationToken.None).GetAwaiter().GetResult();
      var m = new Dictionary<string,object>(); m["width"] = w; m["height"] = h; m["deviceScaleFactor"] = 1; m["mobile"] = false;
      me.Send("Emulation.setDeviceMetricsOverride", m);
      var nav = new Dictionary<string,object>(); nav["url"] = url; me.Send("Page.navigate", nav);
      n = 0; while (!(me.Eval("window.READY === true") is bool) || !(bool)me.Eval("window.READY === true")) { if (++n > 200) throw new Exception("window.READY never became true"); Thread.Sleep(100); }
      var shot = new Dictionary<string,object>(); shot["format"] = "jpeg"; shot["quality"] = 97;
      for (int k = 0; k < idx.Length; k++) {
        me.Eval("Promise.resolve(window.render(" + times[k] + ")).then(function(){return 1})");
        File.WriteAllBytes(Path.Combine(dir, idx[k].ToString("D5") + ".jpg"), Convert.FromBase64String((string)me.Send("Page.captureScreenshot", shot)["data"]));
      }
      try { me.Send("Browser.close", new Dictionary<string,object>()); } catch { }
    } finally {
      if (!proc.WaitForExit(4000)) { try { proc.Kill(); } catch { } }
      try { Directory.Delete(prof, true); } catch { }
    }
  }
  public static void Run(string chrome, string url, string dir, int w, int h, string[] times, int workers) {
    var tasks = new List<Task>(); workers = Math.Max(1, Math.Min(workers, times.Length));
    for (int i = 0; i < workers; i++) {
      var a = new List<int>(); var b = new List<string>();
      for (int k = times.Length * i / workers; k < times.Length * (i + 1) / workers; k++) { a.Add(k); b.Add(times[k]); }
      int[] ia = a.ToArray(); string[] tb = b.ToArray();
      tasks.Add(Task.Factory.StartNew(delegate { Work(chrome, url, dir, w, h, ia, tb); }, TaskCreationOptions.LongRunning));
    }
    Task.WaitAll(tasks.ToArray());
  }
}
'@
$dir = Join-Path ([IO.Path]::GetTempPath()) ("frames_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory $dir | Out-Null
$sw = [Diagnostics.Stopwatch]::StartNew()
try {
  if ($Check) { [string[]]$times = $Check.Split(',') | ForEach-Object { [double]::Parse($_.Trim(), $inv).ToString('R', $inv) } }
  else { [string[]]$times = 0..([int][Math]::Round($Seconds * $Fps) - 1) | ForEach-Object { ([double]$_ / $Fps).ToString('R', $inv) } }
  [PageRenderer]::Run($chrome, ([Uri]$Page).AbsoluteUri, $dir, $Width, $Height, $times, $Workers)
  if ($Check) {
    $cols = [Math]::Min(4, $times.Count); $rows = [Math]::Ceiling($times.Count / $cols)
    & ffmpeg -v error -y -i "$dir\%05d.jpg" -vf "scale=540:-2,tile=${cols}x${rows}:padding=6" -frames:v 1 -q:v 3 $Out
  } else {
    $a = @('-v','error','-y','-framerate',"$Fps",'-i',"$dir\%05d.jpg")
    if ($Audio) { $a += @('-stream_loop','-1','-i',(Resolve-Path $Audio).Path,'-map','0:v','-map','1:a','-c:a','aac','-b:a','192k','-shortest') }
    $a += @('-c:v','libx264','-crf','15','-preset','medium','-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-movflags','+faststart',$Out)
    & ffmpeg @a
  }
  if ($LASTEXITCODE -ne 0) { throw "ffmpeg failed with code $LASTEXITCODE" }
  "OK $Out  frames=$($times.Count)  seconds=$([Math]::Round($sw.Elapsed.TotalSeconds,1))"
} finally { Remove-Item -Recurse -Force $dir }
