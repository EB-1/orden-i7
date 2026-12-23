# Mueve \\DS218plus\home\Backup PC\Musica -> \\DS218plus\music\Esteban (fusiona por carpeta de artista)
# Se puede correr de nuevo despues de un corte: sigue desde donde quedo.
# Nunca sobrescribe un archivo bueno: si existe uno distinto con el mismo nombre, se mueve con " (2)".
# Si robocopy dejo un archivo a medias por un corte (robocopy les pone fecha 1/1/1980), ese se reemplaza.
$src = '\\DS218plus\home\Backup PC\Musica'
$dst = '\\DS218plus\music\Esteban'
$dir = 'C:\Users\Esteban\Documents\Claude\orden\nas'
$log = "$dir\musica_mover.log"
$rlog = "$dir\musica_robocopy.log"
Add-Type -Name Energia3 -Namespace Win -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f);'
[void][Win.Energia3]::SetThreadExecutionState([uint32]'0x80000001')
"=== inicio $(Get-Date)" | Out-File $log -Append -Encoding UTF8
if (-not (Test-Path -LiteralPath $dst)) { 'ABORTADO: no se accede a music\Esteban' | Out-File $log -Append -Encoding UTF8; exit }
if (-not (Test-Path -LiteralPath $src)) { 'Backup PC\Musica ya no existe: no queda nada por mover' | Out-File $log -Append -Encoding UTF8 }
else {
  $antes = @(Get-ChildItem -LiteralPath $src -Recurse -File -Force | Where-Object { $_.FullName -notmatch '\\@eaDir\\' }).Count
  "archivos a mover: $antes" | Out-File $log -Append -Encoding UTF8
  # 0) archivos a medias de un corte anterior: robocopy los marca con fecha 1980 -> se borran del destino para recopiarlos
  $medias = 0
  Get-ChildItem -LiteralPath $src -Recurse -File -Force | Where-Object { $_.FullName -notmatch '\\@eaDir\\' } | ForEach-Object {
    $d = Join-Path $dst $_.FullName.Substring($src.Length + 1)
    if (Test-Path -LiteralPath $d) {
      $fd = Get-Item -LiteralPath $d -Force
      if (($fd.LastWriteTime.Year -le 1980 -and $fd.Length -le $_.Length) -or $fd.Length -eq 0) { Remove-Item -LiteralPath $d -Force; $medias++; "A MEDIAS (se recopia): $d" | Out-File $log -Append -Encoding UTF8 }
    }
  }
  "archivos a medias reemplazados: $medias" | Out-File $log -Append -Encoding UTF8
  # 1) robocopy /MOVE sin pisar nada (/XC /XN /XO excluyen archivos que ya existen distintos en destino)
  & robocopy $src $dst /E /MOVE /XC /XN /XO /XD '@eaDir' '#recycle' /XF desktop.ini Thumbs.db /COPY:DAT /R:2 /W:5 /MT:8 /NP /NDL "/UNILOG+:$rlog" | Out-Null
  "robocopy termino con codigo $LASTEXITCODE" | Out-File $log -Append -Encoding UTF8
  # 2) lo que quedo: si el destino es identico (mismo tamano y fecha) se borra el origen; si es distinto, se mueve con (2)
  $resto = @(Get-ChildItem -LiteralPath $src -Recurse -File -Force | Where-Object { $_.FullName -notmatch '\\@eaDir\\' -and $_.Name -notin 'desktop.ini','Thumbs.db' })
  "quedaron por choque de nombre: $($resto.Count)" | Out-File $log -Append -Encoding UTF8
  foreach ($f in $resto) {
    $rel = $f.FullName.Substring($src.Length + 1)
    $d = Join-Path $dst $rel
    $carp = Split-Path $d -Parent
    if (-not (Test-Path -LiteralPath $carp)) { New-Item -ItemType Directory -Path $carp -Force | Out-Null }
    if (Test-Path -LiteralPath $d) {
      $fd = Get-Item -LiteralPath $d -Force
      if ($fd.Length -eq $f.Length -and [Math]::Abs(($fd.LastWriteTime - $f.LastWriteTime).TotalSeconds) -le 2) {
        Remove-Item -LiteralPath $f.FullName -Force; "IDENTICO (ya estaba): $rel" | Out-File $log -Append -Encoding UTF8; continue
      }
    }
    $b = [IO.Path]::GetFileNameWithoutExtension($d); $e = [IO.Path]::GetExtension($d); $n = 2
    while (Test-Path -LiteralPath $d) { $d = Join-Path $carp ("$b ($n)$e"); $n++ }
    try { Move-Item -LiteralPath $f.FullName -Destination $d -ErrorAction Stop; "RENOMBRADO $rel -> $(Split-Path $d -Leaf)" | Out-File $log -Append -Encoding UTF8 }
    catch { "ERR $rel :: $($_.Exception.Message)" | Out-File $log -Append -Encoding UTF8 }
  }
  # 3) si en Backup PC\Musica solo quedan carpetas vacias o metadatos de Synology (@eaDir), se quita la carpeta
  $quedan = @(Get-ChildItem -LiteralPath $src -Recurse -File -Force | Where-Object { $_.FullName -notmatch '\\@eaDir\\' -and $_.Name -notin 'desktop.ini','Thumbs.db' }).Count
  "archivos de musica que siguen en Backup PC: $quedan" | Out-File $log -Append -Encoding UTF8
  if ($quedan -eq 0) { Remove-Item -LiteralPath $src -Recurse -Force; 'Backup PC\Musica eliminada (estaba vacia)' | Out-File $log -Append -Encoding UTF8 }
}
$total = Get-ChildItem -LiteralPath $dst -Recurse -File -Force | Where-Object { $_.FullName -notmatch '\\@eaDir\\|\\#recycle\\' } | Measure-Object Length -Sum
"music\Esteban ahora: $($total.Count) archivos, $([Math]::Round($total.Sum/1GB,1)) GB" | Out-File $log -Append -Encoding UTF8
[void][Win.Energia3]::SetThreadExecutionState([uint32]'0x80000000')
"=== fin $(Get-Date)" | Out-File $log -Append -Encoding UTF8
