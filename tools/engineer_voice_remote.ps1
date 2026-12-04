param(
    [Parameter(Mandatory = $true)][ValidateSet("ligar", "desligar", "estado")][string]$Acao,
    [int]$Porta = 8766,
    [string]$Pasta = "",
    [string]$Python = "",
    [string]$Modelos = "",
    [string]$Cache = "",
    [string]$Log = "",
    [string]$Escuta = "0.0.0.0"
)
# Liga, desliga ou mostra o servidor de voz dos engenheiros NESTA máquina. O estúdio de outra
# máquina chama isto por SSH (tools/engineer_voice_servers.py).
# "ligar" usa Win32_Process.Create: um processo aberto com Start-Process morreria junto com a
# sessão SSH. "desligar" para só o servidor de voz (os processos com engineer_voice_server.py e a
# porta na linha de comando), nada mais.
$ErrorActionPreference = "Stop"

function Get-VoiceServer {
    Get-CimInstance Win32_Process | Where-Object {
        $_.CommandLine -and $_.CommandLine -match "engineer_voice_server\.py" -and $_.CommandLine -match "--porta $Porta(\s|$)" -and
        $_.CommandLine -notmatch "engineer_voice_remote"
    }
}

$running = @(Get-VoiceServer)
switch ($Acao) {
    "estado" {
        if ($running.Count) { "ligado: pid " + (($running | ForEach-Object { $_.ProcessId }) -join ", ") } else { "desligado" }
    }
    "desligar" {
        if (-not $running.Count) { "já estava desligado"; break }
        foreach ($p in $running) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
        "desligado (pid " + (($running | ForEach-Object { $_.ProcessId }) -join ", ") + ")"
    }
    "ligar" {
        if ($running.Count) { "já estava ligado: pid " + (($running | ForEach-Object { $_.ProcessId }) -join ", "); break }
        if (-not (Test-Path $Python)) { throw "Python não encontrado: $Python" }
        $script = Join-Path $Pasta "tools\engineer_voice_server.py"
        if (-not (Test-Path $script)) { throw "Servidor não encontrado: $script" }
        $sargs = "`"$script`" --host $Escuta --porta $Porta"
        if ($Modelos) { $sargs += " --modelos `"$Modelos`"" }
        if ($Cache) { $sargs += " --cache `"$Cache`"" }
        $line = "`"$Python`" -u $sargs"
        if ($Log) {
            New-Item -ItemType Directory -Force (Split-Path $Log) | Out-Null
            $line = "cmd.exe /c `"$line > `"$Log`" 2>&1`""
        }
        $r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $line; CurrentDirectory = $Pasta }
        if ($r.ReturnValue -ne 0) { throw "Win32_Process.Create falhou (código $($r.ReturnValue))" }
        "iniciado: pid $($r.ProcessId) (escutando em ${Escuta}:$Porta" + $(if ($Log) { "; log em $Log" } else { "" }) + ")"
    }
}
