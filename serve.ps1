param([int]$Port = 8765)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

function Open-UI([int]$p) {
  Start-Process ("http://127.0.0.1:" + $p + "/index.html")
}

# 1) 已经有一个 MarkPad 在跑：直接开浏览器，不再起第二个（保证 origin 不变，数据还在）
try {
  $probe = Invoke-WebRequest -Uri ("http://127.0.0.1:" + $Port + "/index.html") -UseBasicParsing -TimeoutSec 2
  if ($probe.Content -match 'MarkPad') { Open-UI $Port; exit 0 }
} catch {}

# 2) 绑定端口；8765 被别的程序占了就往后挪
$listener = $null
for ($p = $Port; $p -le ($Port + 7); $p++) {
  $l = $null
  try {
    $l = New-Object System.Net.HttpListener
    $l.Prefixes.Add("http://127.0.0.1:" + $p + "/")
    $l.Start()
    $listener = $l
    $Port = $p
    break
  } catch {
    if ($l) { try { $l.Close() } catch {} }
  }
}
if (-not $listener) { exit 1 }

Open-UI $Port

while ($listener.IsListening) {
  try { $ctx = $listener.GetContext() } catch { break }
  $req = $ctx.Request
  $res = $ctx.Response
  try {
    $path = $req.Url.LocalPath.TrimStart('/')
    if ([string]::IsNullOrWhiteSpace($path)) { $path = 'index.html' }
    $full = [IO.Path]::GetFullPath((Join-Path $root $path))
    if (-not $full.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
      $res.StatusCode = 403
    } elseif (Test-Path -LiteralPath $full -PathType Leaf) {
      $bytes = [IO.File]::ReadAllBytes($full)
      $ext = [IO.Path]::GetExtension($full).ToLowerInvariant()
      $res.ContentType = switch ($ext) {
        '.html' { 'text/html; charset=utf-8' }
        '.js'   { 'application/javascript; charset=utf-8' }
        '.mjs'  { 'application/javascript; charset=utf-8' }
        '.css'  { 'text/css; charset=utf-8' }
        '.json' { 'application/json; charset=utf-8' }
        '.wasm' { 'application/wasm' }
        default { 'application/octet-stream' }
      }
      $res.Headers.Add('Cache-Control', 'no-store')
      $res.ContentLength64 = $bytes.Length
      $res.OutputStream.Write($bytes, 0, $bytes.Length)
    } else {
      $res.StatusCode = 404
    }
  } catch {
    try { $res.StatusCode = 500 } catch {}
  } finally {
    try { $res.Close() } catch {}
  }
}
