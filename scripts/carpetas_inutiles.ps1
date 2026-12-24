# Lista de carpetas potencialmente inutiles en el WD (D:\). SOLO LECTURA: no borra ni mueve nada.
# Crea en el Escritorio la carpeta "Revisar carpetas inutiles" con:
#   - un acceso directo por carpeta candidata (doble clic -> se abre en el Explorador, ahi se revisa y se borra a mano)
#   - LEEME.html con la tabla: motivo, tamano, cantidad de archivos, ejemplos de archivos y ruta
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File carpetas_inutiles.ps1 [-Raiz D:\] [-MinMB 20]
param([string]$Raiz = 'D:\', [int]$MinMB = 20)

$ErrorActionPreference = 'SilentlyContinue'
$salida = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Revisar carpetas inutiles'
$excluirRaiz = @('$RECYCLE.BIN', 'System Volume Information', 'found.000', '@eaDir', '@tmp', 'SteamLibrary')

# Extensiones de software / librerias / archivos que no son documentos del usuario
$extSoft = @('.dll','.jar','.class','.exe','.msi','.sys','.ocx','.so','.pyc','.pyd','.lib','.pdb','.cab','.inf',
  '.h','.hpp','.c','.cpp','.cs','.o','.java','.php','.py','.rb','.tld','.manifest','.mui','.cat','.drv','.bpl','.vxd','.ax','.tlb','.node')
$extInstalador = @('.exe','.msi','.iso','.dmg','.pkg','.img','.cab','.msu','.apk')
$extComprimido = @('.zip','.rar','.7z')

# Nombres de carpeta que casi siempre son descartables / regenerables
$nombres = [ordered]@{
  'node_modules'='Librerias de programacion (node_modules)'; '__MACOSX'='Basura de Mac al descomprimir ZIP';
  '.Trashes'='Papelera de Mac'; '.Trash'='Papelera de Mac'; '.Spotlight-V100'='Indice de busqueda de Mac';
  '.fseventsd'='Registro interno de Mac'; '.TemporaryItems'='Temporales de Mac'; '.git'='Historial de codigo (git)';
  '.svn'='Historial de codigo (svn)'; 'ext_lib'='Librerias de un programa'; 'javadoc'='Documentacion de programacion';
  'jre'='Java (programa)'; 'jdk'='Java (programa)'; 'Cache'='Cache (se regenera)'; 'Caches'='Cache (se regenera)';
  'Temp'='Temporales'; 'tmp'='Temporales'; 'Debug'='Compilacion de programa'; 'Release'='Compilacion de programa';
  'Redist'='Instaladores de componentes'; 'vcredist'='Instaladores de componentes'; 'DirectX'='Instaladores de componentes';
  'Drivers'='Drivers de hardware'; 'Treiber'='Drivers de hardware'; 'Program Files'='Programas instalados (copia vieja)';
  'Program Files (x86)'='Programas instalados (copia vieja)'; 'Programme'='Programas instalados (copia vieja)';
  'AppData'='Configuracion de programas (copia vieja)'; 'Application Data'='Configuracion de programas (copia vieja)';
  'Windows'='Copia de Windows'; 'WINNT'='Copia de Windows'; 'Previews.lrdata'='Vistas previas de Lightroom (se regeneran)'
}

Write-Host 'Leyendo archivos de' $Raiz '...'
$dirs = @{}   # ruta -> [size, count, softCount, instaladorBytes, ejemplos(List), comprimidoBytes, comprimidoYaDescomprimidoBytes]
# $tipo: 0 normal, 1 instalador, 2 comprimido, 3 comprimido que ya tiene al lado una carpeta con el mismo nombre
function Add-Dato([string]$d, [long]$len, [bool]$soft, [int]$tipo, [string]$nom) {
  while ($d) {
    $x = $dirs[$d]
    if (-not $x) { $x = @(0L, 0, 0, 0L, (New-Object System.Collections.Generic.List[string]), 0L, 0L); $dirs[$d] = $x }
    $x[0] += $len; $x[1]++; if ($soft) { $x[2]++ }
    if ($tipo -eq 1) { $x[3] += $len } elseif ($tipo -ge 2) { $x[5] += $len; if ($tipo -eq 3) { $x[6] += $len } }
    if ($x[4].Count -lt 4 -and ($tipo -gt 0 -or $soft -or $len -gt 1MB)) { $x[4].Add($nom) }
    $p = [IO.Path]::GetDirectoryName($d)
    if (-not $p -or $p -eq $d -or $p.Length -le 3) { break }
    $d = $p
  }
}
foreach ($top in Get-ChildItem -LiteralPath $Raiz -Directory -Force) {
  if ($excluirRaiz -contains $top.Name) { continue }
  # prefijo \\?\ para que tambien lea las rutas de mas de 260 caracteres
  Get-ChildItem -LiteralPath ('\\?\' + $top.FullName) -Recurse -File -Force | ForEach-Object {
    $e = $_.Extension.ToLower()
    $tipo = 0
    if ($extInstalador -contains $e) { $tipo = 1 }
    elseif ($extComprimido -contains $e) { $tipo = 2; if (Test-Path -LiteralPath (Join-Path $_.DirectoryName $_.BaseName) -PathType Container) { $tipo = 3 } }
    Add-Dato ($_.DirectoryName -replace '^\\\\\?\\', '') $_.Length ($extSoft -contains $e) $tipo $_.Name
  }
}
Write-Host 'Carpetas analizadas:' $dirs.Count

# Evaluar de arriba hacia abajo: si una carpeta ya es candidata, no se listan sus subcarpetas
$cand = New-Object System.Collections.Generic.List[object]
$tomadas = @{}
foreach ($d in ($dirs.Keys | Sort-Object { $_.Length })) {
  $x = $dirs[$d]
  $mb = $x[0] / 1MB
  $padreTomado = $false
  $p = [IO.Path]::GetDirectoryName($d)
  while ($p -and $p.Length -gt 3) { if ($tomadas.ContainsKey($p)) { $padreTomado = $true; break }; $p = [IO.Path]::GetDirectoryName($p) }
  if ($padreTomado) { continue }
  if ($d -match '\\NinjaTrader' -or $d -match '\\Backup Smart Switch') { continue }
  $leaf = Split-Path $d -Leaf
  $motivo = $null
  if ($nombres.Contains($leaf) -and ($mb -ge 1 -or $leaf -like '.*' -or $leaf -eq '__MACOSX')) { $motivo = $nombres[$leaf] }
  elseif ($mb -ge $MinMB -and $x[1] -ge 20 -and ($x[2] / $x[1]) -ge 0.7) { $motivo = 'Programa o librerias (no parecen documentos tuyos)' }
  elseif ($mb -ge 50 -and ($x[3] / [double]$x[0]) -ge 0.7) { $motivo = 'Instaladores de programas (.exe/.msi/.iso): casi siempre se pueden bajar de nuevo' }
  elseif ($mb -ge 20 -and ($x[6] / [double]$x[0]) -ge 0.7) { $motivo = 'ZIP/RAR que YA ESTAN DESCOMPRIMIDOS al lado (el comprimido sobra)' }
  elseif ($mb -ge 100 -and (($x[3] + $x[5]) / [double]$x[0]) -ge 0.7) { $motivo = 'Comprimidos (.zip/.rar) e instaladores: revisar si se necesitan' }
  if ($motivo) {
    $cand.Add([pscustomobject]@{ Ruta = $d; Motivo = $motivo; MB = [Math]::Round($mb, 1); Archivos = $x[1]; Ejemplos = ($x[4] -join ', ') })
    $tomadas[$d] = $true
  }
}
Write-Host 'Candidatas:' $cand.Count

# Salida: accesos directos + LEEME.html
New-Item -ItemType Directory -Path $salida -Force | Out-Null
Get-ChildItem -LiteralPath $salida -Filter *.lnk | Remove-Item -Force
$sh = New-Object -ComObject WScript.Shell
$i = 0
$filas = New-Object System.Text.StringBuilder
foreach ($c in ($cand | Sort-Object MB -Descending)) {
  $i++
  $tam = if ($c.MB -ge 1024) { '{0:N1} GB' -f ($c.MB / 1024) } else { '{0:N0} MB' -f $c.MB }
  $corto = ($c.Ruta.Substring(3) -replace '[\\/:*?"<>|]', ' - ')
  if ($corto.Length -gt 90) { $corto = '...' + $corto.Substring($corto.Length - 87) }
  $lnk = Join-Path $salida ('{0:D3} [{1}] {2}.lnk' -f $i, $tam, $corto)
  $s = $sh.CreateShortcut($lnk); $s.TargetPath = $c.Ruta; $s.Description = $c.Motivo; $s.Save()
  $url = 'file:///' + ($c.Ruta -replace '\\', '/')
  [void]$filas.AppendFormat('<tr><td>{0:D3}</td><td>{1}</td><td class=n>{2}</td><td class=n>{3}</td><td><a href="{4}">{5}</a><div class=e>{6}</div></td></tr>',
    $i, [Net.WebUtility]::HtmlEncode($c.Motivo), $tam, $c.Archivos, [Uri]::EscapeUriString($url), [Net.WebUtility]::HtmlEncode($c.Ruta), [Net.WebUtility]::HtmlEncode($c.Ejemplos))
}
$totalGB = [Math]::Round((($cand | Measure-Object MB -Sum).Sum) / 1024, 1)
$html = @"
<!DOCTYPE html><html lang=es><head><meta charset=utf-8><title>Carpetas para revisar</title>
<style>body{font:14px Segoe UI,sans-serif;margin:24px;color:#222}table{border-collapse:collapse;width:100%}
td,th{border-bottom:1px solid #ddd;padding:6px;text-align:left;vertical-align:top}.n{text-align:right;white-space:nowrap}
.e{color:#777;font-size:12px}th{background:#f3f3f3;position:sticky;top:0}</style></head><body>
<h1>Carpetas potencialmente in&uacute;tiles en el WD</h1>
<p>$($cand.Count) carpetas, $totalGB GB en total. <b>No se borr&oacute; nada.</b>
Para revisar una carpeta, abr&iacute; el <b>acceso directo con el mismo n&uacute;mero</b> en esta misma carpeta del Escritorio:
se abre en el Explorador y ah&iacute; pod&eacute;s mirar y borrar. Lo que borres va a la papelera.</p>
<table><tr><th>#</th><th>Motivo</th><th>Tama&ntilde;o</th><th>Archivos</th><th>Carpeta (y ejemplos de archivos)</th></tr>
$($filas.ToString())
</table></body></html>
"@
[IO.File]::WriteAllText((Join-Path $salida 'LEEME.html'), $html, (New-Object Text.UTF8Encoding $true))
Write-Host 'Listo:' $salida
