# Duplicados DENTRO del Synology, comparando por CONTENIDO (hash MD5), no por nombre.
# Carpetas: \\DS218plus\home, \music, \photo. NUNCA toca los discos USB (usbshare*).
#
# Paso 1 (por defecto, SOLO LECTURA): arma el plan y el resumen.
#   powershell -NoProfile -ExecutionPolicy Bypass -File synology_duplicados.ps1
#   -> nas\dup_plan.tsv     (hash, tamano, se_queda, sobrante)
#   -> nas\dup_resumen.html (totales y por par de carpetas)
# Paso 2 (solo con el OK de Esteban): mueve los sobrantes a \\DS218plus\<carpeta>\_Duplicados\<ruta original>
#   (dentro de la misma carpeta compartida = renombrar, es instantaneo). No borra nada.
#   powershell ... -File synology_duplicados.ps1 -Ejecutar
# Deshacer: powershell ... -File synology_duplicados.ps1 -Deshacer   (devuelve todo a su lugar segun dup_movidos.tsv)
param([switch]$Ejecutar, [switch]$Deshacer, [long]$MinBytes = 10240)

$ErrorActionPreference = 'Stop'
$nas = '\\DS218plus'
$shares = @('home', 'music', 'photo')
$dir = 'C:\Users\Esteban\Documents\Claude\orden\nas'
$plan = "$dir\dup_plan.tsv"
$movidos = "$dir\dup_movidos.tsv"
$log = "$dir\dup.log"
function Write-Log([string]$m) { $l = '{0:HH:mm:ss} {1}' -f (Get-Date), $m; $l | Out-File $log -Append -Encoding UTF8; Write-Host $l }
function Get-Share([string]$p) { $p.Substring($nas.Length + 1).Split('\')[0] }
function Get-Zona([string]$p) { $s = $p.Substring($nas.Length + 1).Split('\'); ($s[0..([Math]::Min(2, $s.Count - 2))]) -join '\' }

$extAudio = @('.mp3','.flac','.m4a','.wav','.wma','.aac','.ogg','.aiff','.aif','.alac','.m4b','.ape','.opus')
$extFoto  = @('.jpg','.jpeg','.png','.heic','.heif','.gif','.bmp','.tif','.tiff','.raw','.cr2','.nef','.arw','.dng','.webp',
              '.mp4','.mov','.avi','.mkv','.m4v','.3gp','.mts','.m2ts','.mpg','.mpeg','.wmv')

# Puntaje: el MENOR se queda. Reglas pensadas para que cada cosa quede en su lugar "oficial".
function Get-Puntaje([string]$p) {
  $q = $p.ToLower(); $e = [IO.Path]::GetExtension($q); $sh = Get-Share $p; $s = 0
  if ($extAudio -contains $e) { if ($sh -eq 'music') { $s -= 100 } }                       # musica -> carpeta music
  if ($extFoto -contains $e) {                                                               # fotos/videos -> Synology Photos
    if ($q -like "$($nas.ToLower())\home\photos\*" -or $sh -eq 'photo') { $s -= 50 }
    if ($q -like '*\backup pc\*') { $s += 30 }
  } elseif ($q -like '*\backup pc\*') { $s -= 20 }                                           # documentos -> estructura del WD
  if ($q -match '\\(mobilebackup|backup s10e|tinas back up)\\') { $s += 10 }                 # copias automaticas de celulares
  if ($q -match '\\[^\\]*backup[^\\]*\\') { $s += 5 }
  if ([IO.Path]::GetFileNameWithoutExtension($q) -match '(\(\d+\)|[ _-]kopie|[ _-]copia|copy|[ _-]\d)$') { $s += 30 }   # nombres tipo "foto (2)"
  $s += ($p.Split('\').Count)                                                                # menos profundo = mejor
  return $s
}

# ---------- Deshacer ----------
if ($Deshacer) {
  if (-not (Test-Path $movidos)) { Write-Log 'No hay dup_movidos.tsv'; exit }
  $n = 0
  foreach ($l in (Get-Content $movidos -Encoding UTF8)) {
    $a = $l.Split("`t"); if ($a.Count -lt 2) { continue }
    if ((Test-Path -LiteralPath $a[1]) -and -not (Test-Path -LiteralPath $a[0])) {
      New-Item -ItemType Directory -Path (Split-Path $a[0] -Parent) -Force | Out-Null
      Move-Item -LiteralPath $a[1] -Destination $a[0]; $n++
    }
  }
  Write-Log "DESHACER: $n archivos devueltos a su lugar"; exit
}

# ---------- Ejecutar plan ya aprobado ----------
if ($Ejecutar) {
  if (-not (Test-Path $plan)) { Write-Log 'Primero hay que generar el plan (correr sin -Ejecutar)'; exit }
  Write-Log '=== EJECUTAR: mover sobrantes a _Duplicados'
  $ok = 0; $mal = 0
  foreach ($l in (Get-Content $plan -Encoding UTF8 | Select-Object -Skip 1)) {
    $a = $l.Split("`t"); $sobra = $a[3]
    if (-not (Test-Path -LiteralPath $sobra) -or -not (Test-Path -LiteralPath $a[2])) { continue }   # si falta el que se queda, no se toca
    $sh = Get-Share $sobra
    $dest = Join-Path "$nas\$sh\_Duplicados" $sobra.Substring("$nas\$sh\".Length)
    try {
      New-Item -ItemType Directory -Path (Split-Path $dest -Parent) -Force | Out-Null
      Move-Item -LiteralPath $sobra -Destination $dest
      "$sobra`t$dest" | Out-File $movidos -Append -Encoding UTF8; $ok++
    } catch { Write-Log "ERR $sobra :: $($_.Exception.Message)"; $mal++ }
    if (($ok + $mal) % 500 -eq 0) { Write-Log "progreso movidos $ok  errores $mal" }
  }
  Write-Log "=== fin EJECUTAR: movidos $ok, errores $mal"; exit
}

# ---------- Paso 1: plan (solo lectura) ----------
'' | Out-File $log -Encoding UTF8
Write-Log '=== inicio plan de duplicados (solo lectura)'
foreach ($s in $shares) { if (-not (Test-Path "$nas\$s")) { Write-Log "ABORTADO: no se accede a $nas\$s"; exit } }
$todos = New-Object System.Collections.Generic.List[object]
foreach ($s in $shares) {
  Get-ChildItem -LiteralPath "$nas\$s" -Recurse -File -Force -ErrorAction SilentlyContinue |
    Where-Object { $_.Length -ge $MinBytes -and $_.FullName -notmatch '\\(@eaDir|#recycle|@tmp|_Duplicados|#snapshot)\\' } |
    ForEach-Object { $todos.Add($_) }
  Write-Log "inventario $s listo ($($todos.Count) acumulados)"
}
$porTam = $todos | Group-Object Length | Where-Object { $_.Count -gt 1 }
Write-Log "grupos con el mismo tamano: $($porTam.Count)"

$md5 = [Security.Cryptography.MD5]::Create()
function Get-HashParcial([string]$p, [long]$len) {      # primeros y ultimos 64 KB: descarta rapido los distintos
  $fs = [IO.File]::OpenRead($p)
  try {
    $n = [int][Math]::Min(65536, $len); $b = New-Object byte[] ($n * 2)
    [void]$fs.Read($b, 0, $n); if ($len -gt $n) { [void]$fs.Seek(-$n, 'End'); [void]$fs.Read($b, $n, $n) }
    return [BitConverter]::ToString($md5.ComputeHash($b))
  } finally { $fs.Dispose() }
}
function Get-HashTotal([string]$p) { $fs = [IO.File]::OpenRead($p); try { [BitConverter]::ToString($md5.ComputeHash($fs)) } finally { $fs.Dispose() } }

"hash`ttamano`tse_queda`tsobrante" | Out-File $plan -Encoding UTF8
$grupos = 0; $sobrantes = 0; [long]$bytes = 0; $pares = @{}; $k = 0
foreach ($g in $porTam) {
  $k++; if ($k % 500 -eq 0) { Write-Log "comparando $k/$($porTam.Count)  duplicados hasta ahora: $sobrantes ($([Math]::Round($bytes/1GB,1)) GB)" }
  $len = [long]$g.Name
  $parc = $g.Group | Group-Object { try { Get-HashParcial $_.FullName $len } catch { [guid]::NewGuid() } } | Where-Object { $_.Count -gt 1 }
  foreach ($pg in $parc) {
    $tot = if ($len -le 131072) { ,$pg } else { $pg.Group | Group-Object { try { Get-HashTotal $_.FullName } catch { [guid]::NewGuid() } } | Where-Object { $_.Count -gt 1 } }
    foreach ($tg in $tot) {
      $orden = $tg.Group | Sort-Object @{ e = { Get-Puntaje $_.FullName } }, @{ e = { $_.FullName.Length } }, FullName
      $queda = $orden[0].FullName; $grupos++
      foreach ($o in ($orden | Select-Object -Skip 1)) {
        "$($tg.Name)`t$len`t$queda`t$($o.FullName)" | Out-File $plan -Append -Encoding UTF8
        $sobrantes++; $bytes += $len
        $par = (Get-Zona $o.FullName) + '  ->  se queda en  ' + (Get-Zona $queda)
        if (-not $pares[$par]) { $pares[$par] = @(0, 0L) }; $pares[$par][0]++; $pares[$par][1] += $len
      }
    }
  }
}
Write-Log "=== PLAN: $grupos grupos identicos, $sobrantes copias sobrantes, $([Math]::Round($bytes/1GB,1)) GB a liberar"

$filas = ($pares.GetEnumerator() | Sort-Object { $_.Value[1] } -Descending | ForEach-Object {
  '<tr><td>{0}</td><td class=n>{1:N0}</td><td class=n>{2:N1} GB</td></tr>' -f [Net.WebUtility]::HtmlEncode($_.Key), $_.Value[0], ($_.Value[1] / 1GB) }) -join "`n"
$html = @"
<!DOCTYPE html><html lang=es><head><meta charset=utf-8><title>Duplicados en el Synology</title>
<style>body{font:14px Segoe UI,sans-serif;margin:24px}table{border-collapse:collapse}td,th{border-bottom:1px solid #ddd;padding:6px 10px;text-align:left}.n{text-align:right}</style></head><body>
<h1>Duplicados dentro del Synology (por contenido)</h1>
<p><b>$sobrantes</b> copias sobrantes en <b>$grupos</b> grupos de archivos id&eacute;nticos: se liberan <b>$([Math]::Round($bytes/1GB,1)) GB</b>.
Todav&iacute;a <b>no se movi&oacute; nada</b>. Si lo aprob&aacute;s, los sobrantes van a <code>_Duplicados</code> dentro de cada carpeta y se pueden devolver.</p>
<table><tr><th>De d&oacute;nde sale la copia sobrante &rarr; d&oacute;nde queda la que se conserva</th><th>Archivos</th><th>Tama&ntilde;o</th></tr>
$filas
</table><p>Detalle archivo por archivo: dup_plan.tsv</p></body></html>
"@
[IO.File]::WriteAllText("$dir\dup_resumen.html", $html, (New-Object Text.UTF8Encoding $true))
Write-Log '=== fin plan'
