# Run only in the disposable, isolated 25H2 comparison VM.
param([ValidateSet('native','blood')]$Engine,[ValidateSet('provider','shell')]$Group,[bool]$Retry)
$ErrorActionPreference='Stop'
Set-Location C:\Replay
if ($env:COMPUTERNAME -ne 'WMIC25TEST' -or (Get-FileHash plan.json).Hash -ne '9d9c4b74dfdb6d056f7f2940eb99e67e75f79737c659c10802bdf94657b037e2') {throw 'Unexpected guest or case set'}
$cases=Get-Content plan.json -Raw | ConvertFrom-Json
$wanted=if($Retry){Get-Content retry.txt}
$native="$env:windir\System32\wbem\WMIC.exe"
if($Engine -eq 'native' -and (Get-FileHash $native).Hash -ne '7C7F386BB7C70263FD835DC58791B6DD73FC6617C27751B5503DBA8D0CDDA690'){throw 'Unexpected native WMIC'}
$binary=if($Engine -eq 'blood'){(Get-FileHash C:\Replay\wmicport.exe).Hash}else{(Get-FileHash $native).Hash}
$file=[IO.StreamWriter]::new("C:\Replay\$Engine-$Group.jsonl",$false,[Text.UTF8Encoding]::new($false))
try {
foreach($case in $cases){
 if($case.group -ne $Group -or ($Retry -and $case.id -notin $wanted)){continue}
 $p=[Diagnostics.Process]::new()
 $info=$p.StartInfo
 $a=$case.args
 $info.WorkingDirectory='C:\Replay'
 $info.FileName=$native
 $info.Arguments=$a
 if($Engine -eq 'blood'){
    $info.FileName='C:\Replay\wmicport.exe'
    $mode=if($Group -eq 'shell'){'shell'}else{'live'}
    $escaped=($a -replace '(\\*)"', '$1$1\"') -replace '(\\+)$','$1$1'
    $info.Arguments=$mode+' assets "'+$escaped+'" WMIC25TEST sheets'
 }
 $info.UseShellExecute=$false
 $info.RedirectStandardInput=$true
 $info.RedirectStandardOutput=$true
 $info.RedirectStandardError=$true
 $null=$p.Start()
 $out=[IO.MemoryStream]::new();$err=[IO.MemoryStream]::new()
 $t=$p.StandardOutput.BaseStream.CopyToAsync($out);$u=$p.StandardError.BaseStream.CopyToAsync($err)
 $bytes=[Convert]::FromBase64String($case.stdin)
 if($bytes.Length){$p.StandardInput.BaseStream.Write($bytes,0,$bytes.Length)}
 $p.StandardInput.Close()
 $timeout=!$p.WaitForExit(20000)
 if($timeout){$p.Kill();$p.WaitForExit()}
 $t.Wait();$u.Wait()
 $file.WriteLine(([pscustomobject]@{binary=$binary;id=$case.id;code=$p.ExitCode;timeout=$timeout;stdout=[Convert]::ToBase64String($out.ToArray());stderr=[Convert]::ToBase64String($err.ToArray())}|ConvertTo-Json -Compress))
 $p.Dispose();$out.Dispose();$err.Dispose()
}
} finally {$file.Dispose()}
