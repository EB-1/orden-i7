# Orden PC / WD / Synology

Scripts para ordenar el disco WD (D:) de la PC y el Synology DS218+ de casa.
Se copian a `C:\Users\Esteban\Documents\Claude\orden\` en la PC y se corren desde ahi:

```
powershell -NoProfile -ExecutionPolicy Bypass -File <script>.ps1
```

Ninguno toca los discos USB del Synology (usbshare1, usbshare3).

| Script | Que hace | Borra/mueve? |
|---|---|---|
| `scripts/musica_mover.ps1` | Mueve `home\Backup PC\Musica` a `music\Esteban` (fusiona por artista). Se puede volver a correr tras un corte. | Mueve. Nunca pisa: choques -> " (2)". |
| `scripts/carpetas_inutiles.ps1` | Lista carpetas del WD que probablemente sobran (programas, librerias, instaladores, basura de Mac, cache, rutas larguisimas). Crea en el Escritorio `Revisar carpetas inutiles` con un acceso directo por carpeta y `LEEME.html`. | No. Solo lectura. |
| `scripts/synology_duplicados.ps1` | Duplicados dentro del Synology por contenido (MD5). Paso 1 arma plan + `dup_resumen.html`. `-Ejecutar` mueve sobrantes a `_Duplicados` de cada carpeta. `-Deshacer` los devuelve. | Solo con `-Ejecutar`, y no borra: mueve a `_Duplicados`. |

## Reglas de "que copia se queda" (duplicados)

- Musica -> la de `music`.
- Fotos y videos -> la de Synology Photos (`home\Photos` o `photo`); las de `Backup PC` son las que sobran.
- Documentos y demas -> la de `Backup PC` (estructura del WD).
- Penalizadas: copias automaticas de celulares (`MobileBackup`, `Backup s10e`, `Tinas Back Up`), nombres tipo `foto (2)`, `- Kopie`, `- copia`.
- Empate: la ruta mas corta.

Ojo para la futura sincronizacion WD -> Synology: el indice del Synology tiene que **ignorar `_Duplicados`**
y reconocer un archivo del WD como "ya respaldado" aunque este en Photos o en music (como hace `backup_faltantes.ps1`),
si no se volverian a copiar las fotos que la limpieza saco de `Backup PC`.
