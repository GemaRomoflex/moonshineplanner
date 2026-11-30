<# :
@echo off
setlocal
title Sincronizador de Outlook - Moonshine Flow Manager
color 0B

echo ====================================================================
echo   MOONSHINE FLOW MANAGER ^| SINCRONIZADOR DE OUTLOOK 24/7
echo   Conector Local de Microsoft Outlook para la Aplicacion Web
echo ====================================================================
echo.

:: Ejecutar el motor de PowerShell integrado en este mismo archivo (100%% Standalone)
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$content = [System.IO.File]::ReadAllText('%~f0', [System.Text.Encoding]::UTF8); Invoke-Expression $content"

if %ERRORLEVEL% NEQ 0 (
    echo.
    echo [AVISO] El sincronizador se ha cerrado o ha ocurrido un error.
    pause
)
exit /b %ERRORLEVEL%
: end batch / begin powershell #>

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$Host.UI.RawUI.WindowTitle = "Moonshine Flow — Sincronizador de Outlook Activo"

# Carpeta de caché local segura en AppData del usuario
$installDir = Join-Path $env:LOCALAPPDATA "MoonshineAxiom"
if (-not (Test-Path $installDir)) {
    try { New-Item -ItemType Directory -Path $installDir -Force | Out-Null } catch {}
}
$cacheFile = Join-Path $installDir "outlook_cache.json"

# Probar puertos candidatos en caso de conflicto
$portsToTry = @(8080, 8081, 8082, 8085, 8090)
$listener = $null
$port = 8080

foreach ($p in $portsToTry) {
    try {
        $testListener = New-Object System.Net.HttpListener
        $testListener.Prefixes.Add("http://localhost:$p/")
        $testListener.Prefixes.Add("http://127.0.0.1:$p/")
        $testListener.Start()
        $listener = $testListener
        $port = $p
        break
    } catch {
        if ($testListener) {
            try { $testListener.Close() } catch {}
        }
    }
}

if (-not $listener) {
    Write-Host "[ERROR CRITICO] No se pudo abrir ningun puerto HTTP local (8080, 8081, 8082)." -ForegroundColor Red
    Write-Host "Es posible que una politica de firewall corporativo o antivirus este bloqueando puertos locales." -ForegroundColor Yellow
    Write-Host "Presiona cualquier tecla para cerrar..." -ForegroundColor Gray
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
    exit 1
}

$prefix = "http://localhost:$port/"

# Verificar estado de Outlook
$outlookRunning = (Get-Process OUTLOOK -ErrorAction SilentlyContinue) -ne $null
if (-not $outlookRunning) {
    Write-Host "[INFO] Microsoft Outlook no estaba abierto. Iniciando Outlook..." -ForegroundColor Yellow
    try { Start-Process "outlook.exe" -ErrorAction SilentlyContinue } catch {}
}

Clear-Host
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "    MOONSHINE FLOW MANAGER | SINCRONIZADOR DE OUTLOOK 24/7             " -ForegroundColor Green
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "  [OK] Conector Local Activo:  $prefix" -ForegroundColor Yellow
Write-Host "  [OK] Estado de Outlook:      $(if (Get-Process OUTLOOK -ErrorAction SilentlyContinue) { 'CONECTADO Y LISTO' } else { 'Iniciando en segundo plano...' })" -ForegroundColor Cyan
Write-Host "----------------------------------------------------------------------" -ForegroundColor DarkGray
Write-Host "  INSTRUCCIONES:" -ForegroundColor White
Write-Host "  1. Regresa a tu navegador donde tienes abierta la app de Moonshine." -ForegroundColor White
Write-Host "  2. Haz clic en el boton 'Escanear Outlook' en la Bandeja de Solicitudes." -ForegroundColor White
Write-Host "  3. Tus correos con pedidos de estructuras se leeran automaticamente." -ForegroundColor White
Write-Host ""
Write-Host "  NOTA: Manten esta ventana abierta o minimizada mientras uses la app." -ForegroundColor Magenta
Write-Host "  Para detener el sincronizador simplemente cierra esta ventana." -ForegroundColor Gray
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host ""

# Función para escanear Outlook
function Get-OutlookMoonshineEmails {
    param(
        [string[]]$Keywords = @("moonshine", "estructuras", "estructura", "extructura", "extructuras", "mesas", "mesa", "carritos", "carrito", "carito", "carro", "carros", "racks", "rack", "rak", "estaciones", "estacion", "estación", "estasion", "perfil", "perfiles", "correo", "correos", "email", "solicitud", "solicitudes", "pedido", "pedidos", "ticket", "tickets", "tiket", "msh", "urgente", "urjente", "ensamble", "ensanble"),
        [int]$MaxResults = 25
    )

    $proc = Get-Process OUTLOOK -ErrorAction SilentlyContinue
    if (-not $proc) {
        try { Start-Process "outlook.exe" -ErrorAction SilentlyContinue } catch {}
        Start-Sleep -Milliseconds 600
        $proc = Get-Process OUTLOOK -ErrorAction SilentlyContinue
    }

    if (-not $proc) {
        $cached = @()
        if ($cacheFile -and (Test-Path $cacheFile)) {
            try { $cached = Get-Content $cacheFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch {}
        }
        return @{
            success = $false
            outlookRunning = $false
            message = "Microsoft Outlook no esta abierto en este equipo. Por favor abre Outlook para sincronizar."
            emails = if ($cached) { $cached } else { @() }
        }
    }

    try {
        $outlook = New-Object -ComObject Outlook.Application
        $ns = $outlook.GetNameSpace("MAPI")
        $inbox = $ns.GetDefaultFolder(6) # 6 = olFolderInbox
        
        $items = $inbox.Items
        $items.Sort("[ReceivedTime]", $true) # Más recientes primero
        
        $results = @()
        $inspected = 0
        
        # Normalizar palabras clave
        $cleanKws = @()
        foreach ($k in $Keywords) {
            if ($k -and $k.Trim() -ne "") {
                $cleanKws += $k.Trim().ToLower()
            }
        }
        if ($cleanKws.Count -eq 0) {
            $cleanKws = @("moonshine", "estructuras", "estructura", "extructura", "extructuras", "mesas", "mesa", "carritos", "carrito", "carito", "carro", "carros", "racks", "rack", "rak", "estaciones", "estacion", "estación", "estasion", "perfil", "perfiles", "correo", "correos", "email", "solicitud", "solicitudes", "pedido", "pedidos", "ticket", "tickets", "tiket", "msh", "urgente", "urjente", "ensamble", "ensanble")
        }
        
        foreach ($item in $items) {
            $inspected++
            if ($inspected -gt 180 -or $results.Count -ge $MaxResults) { break }
            
            try {
                $subject = [string]$item.Subject
                $body = [string]$item.Body
                $subLower = $subject.ToLower()
                $bodyLower = $body.ToLower()
                $fullText = "$subLower $bodyLower"
                
                $matchedWords = @()
                foreach ($kw in $cleanKws) {
                    if ($fullText.Contains($kw)) {
                        $matchedWords += $kw
                    }
                }
                
                # Detección de patrones difusos y folios
                if ($fullText -match "msh-\d{4}-\d{3}|msh\d+|extr?u[ck]tura|carr?ito|estaci[oó]n|estasi[oó]n|ur[gj]ente|ti[ck]+et|ensam?n?ble") {
                    if ($matchedWords.Count -eq 0) {
                        $matchedWords += "patrón-detectado"
                    }
                }
                
                if ($matchedWords.Count -gt 0) {
                    $senderName = try { $item.SenderName } catch { "Desconocido" }
                    $senderEmail = try { $item.SenderEmailAddress } catch { "" }
                    $received = try { $item.ReceivedTime.ToString("yyyy-MM-dd HH:mm:ss") } catch { "" }
                    $importance = switch ($item.Importance) {
                        2 { "Alta" }
                        0 { "Baja" }
                        Default { "Normal" }
                    }
                    
                    $clean = ($body -replace "[\r\n\t]+", " ").Trim()
                    $preview = if ($clean.Length -gt 250) { $clean.Substring(0, 250) + "..." } else { $clean }
                    
                    # Detección de estructura sugerida
                    $sugerenciaEstructura = ""
                    if ($fullText -match "carr?o|carr?ito|kitting|tugger|charolas?") { $sugerenciaEstructura = "Carro de Transporte ESD (Kitting)" }
                    elseif ($fullText -match "ra[ck]|fifo|gravedad") { $sugerenciaEstructura = "Rack Dinámico FIFO por Gravedad (4 Niveles)" }
                    elseif ($fullText -match "mesa|estaci[oó]n|estasi[oó]n|workstation|ensam?n?ble") { $sugerenciaEstructura = "Estación de Trabajo / Mesa de Ensamble Ergonómica" }
                    elseif ($fullText -match "shadow|5s|tablero") { $sugerenciaEstructura = "Shadow Board / Tablero de Herramientas 5S" }
                    elseif ($fullText -match "poka|fixture") { $sugerenciaEstructura = "Dispositivo Poka-Yoke / Fixture Mecánico" }
                    elseif ($fullText -match "inspecci[oó]n|calidad") { $sugerenciaEstructura = "Mesa de Inspección de Calidad con Iluminación" }
                    elseif ($fullText -match "perfil|perfiles|extr?u[ck]tura") { $sugerenciaEstructura = "Estación de Trabajo / Mesa de Ensamble Ergonómica" }

                    # Detección de prioridad
                    $prioridadSugerida = $importance
                    if ($fullText -match "ur[gj]ente|l[ií]nea\s*parada|emergencia|cr[ií]tico|paro") {
                        $prioridadSugerida = "Crítica"
                    } elseif ($fullText -match "kaizen|npi|asap|pronto|alta") {
                        $prioridadSugerida = "Alta"
                    }

                    # Detección de área de planta
                    $areaSugerida = ""
                    if ($fullText -match "smt\s*0?1") { $areaSugerida = "Línea SMT 01" }
                    elseif ($fullText -match "smt\s*0?2") { $areaSugerida = "Línea SMT 02" }
                    elseif ($fullText -match "smt\s*0?3") { $areaSugerida = "Línea SMT 03" }
                    elseif ($fullText -match "backend\s*a") { $areaSugerida = "Ensamble Backend A" }
                    elseif ($fullText -match "backend\s*b") { $areaSugerida = "Ensamble Backend B" }
                    elseif ($fullText -match "calidad") { $areaSugerida = "Calidad & NPI" }
                    elseif ($fullText -match "almac[eé]n|kitting") { $areaSugerida = "Almacén de Componentes" }
                    elseif ($fullText -match "pruebas|testing") { $areaSugerida = "Área de Pruebas / Testing" }

                    # Detección de folio
                    $folioDetectado = ""
                    $folioMatch = [regex]::Match($fullText, "msh-\d{4}-\d{3}|msh-\d+|msh\d+", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                    if ($folioMatch.Success) {
                        $folioDetectado = $folioMatch.Value.ToUpper()
                    }

                    $categoriaDetectada = "NUEVO_PEDIDO"
                    if ($folioDetectado -ne "" -or ($fullText -match "estatus|status|avance|c[oó]mo va|cu[aá]ndo queda|cu[aá]ndo entregan|fecha de entrega|seguimiento")) {
                        $categoriaDetectada = "ESTATUS_TICKET"
                    } elseif ($fullText -match "hazme|ocupa|ap[oó]yame|ayuda|urge|podr[ií]an" -and (-not ($fullText -match "plano|croquis|medidas|especificaci[oó]n|solicitud formal"))) {
                        $categoriaDetectada = "SIN_TICKET"
                    }
                    
                    $palabrasTexto = ($matchedWords | Select-Object -Unique) -join ", "
                    
                    $results += @{
                        id = [string]$item.EntryID
                        subject = $subject
                        sender = $senderName
                        senderEmail = $senderEmail
                        receivedTime = $received
                        preview = $preview
                        body = if ($body.Length -gt 2000) { $body.Substring(0, 2000) } else { $body }
                        importance = $importance
                        sugerenciaEstructura = $sugerenciaEstructura
                        prioridadSugerida = $prioridadSugerida
                        areaSugerida = $areaSugerida
                        palabrasDetectadas = $palabrasTexto
                        categoriaDetectada = $categoriaDetectada
                        folioDetectado = $folioDetectado
                    }
                }
            } catch {}
        }
        
        # Guardar en caché local
        if ($results.Count -gt 0) {
            try {
                $results | ConvertTo-Json -Depth 5 | Set-Content $cacheFile -Encoding UTF8
            } catch {}
        }

        return @{
            success = $true
            outlookRunning = $true
            count = $results.Count
            emails = $results
        }
    } catch {
        # Si falla el COM, intentar devolver la copia guardada
        $cached = @()
        if ($cacheFile -and (Test-Path $cacheFile)) {
            try { $cached = Get-Content $cacheFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch {}
        }
        return @{
            success = $false
            outlookRunning = $true
            message = $_.Exception.Message
            emails = if ($cached) { $cached } else { @() }
        }
    }
}

# Bucle principal del servidor HTTP
try {
    while ($listener.IsListening) {
        $context = $listener.GetContext()
        $request = $context.Request
        $response = $context.Response

        # CORS Headers completos y Private Network Access para permitir llamadas desde la nube
        $response.AddHeader("Access-Control-Allow-Origin", "*")
        $response.AddHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        $response.AddHeader("Access-Control-Allow-Headers", "*")
        $response.AddHeader("Access-Control-Allow-Private-Network", "true")

        if ($request.HttpMethod -eq "OPTIONS") {
            $response.StatusCode = 200
            $response.Close()
            continue
        }

        $localPath = $request.Url.LocalPath

        # API: Escaneo de Outlook
        if ($localPath -eq "/api/scan-outlook") {
            $timestamp = (Get-Date).ToString("HH:mm:ss")
            Write-Host "[$timestamp] Peticion de escaneo recibida desde el navegador..." -ForegroundColor DarkCyan -NoNewline
            
            $defaultKeywords = @("moonshine", "estructuras", "estructura", "extructura", "extructuras", "mesas", "mesa", "carritos", "carrito", "carito", "carro", "carros", "racks", "rack", "rak", "estaciones", "estacion", "estación", "estasion", "perfil", "perfiles", "correo", "correos", "email", "solicitud", "solicitudes", "pedido", "pedidos", "ticket", "tickets", "tiket", "msh", "urgente", "urjente", "ensamble", "ensanble")
            $keywordsList = $defaultKeywords
            if ($request.QueryString["keyword"]) {
                $rawParam = [System.Web.HttpUtility]::UrlDecode($request.QueryString["keyword"])
                if (-not $rawParam) { $rawParam = $request.QueryString["keyword"] }
                $splitKws = $rawParam -split "[,|;]" | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ -ne "" }
                if ($splitKws.Count -gt 0) { $keywordsList = $splitKws }
            }
            $limit = 25
            if ($request.QueryString["limit"]) {
                [int]::TryParse($request.QueryString["limit"], [ref]$limit) | Out-Null
            }

            $scanResult = Get-OutlookMoonshineEmails -Keywords $keywordsList -MaxResults $limit
            $jsonString = $scanResult | ConvertTo-Json -Depth 5
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($jsonString)

            $response.ContentType = "application/json; charset=utf-8"
            $response.ContentLength64 = $bytes.Length
            $response.OutputStream.Write($bytes, 0, $bytes.Length)
            $response.Close()
            
            Write-Host " OK ($($scanResult.emails.Count) correos)" -ForegroundColor Green
            continue
        }

        # API: Enviar Respuesta
        if ($localPath -eq "/api/send-reply") {
            $entryId = $request.QueryString["entryId"]
            $toEmail = $request.QueryString["to"]
            $subj = $request.QueryString["subject"]
            $replyBody = $request.QueryString["body"]
            
            if ($request.HttpMethod -eq "POST" -and $request.HasEntityBody) {
                try {
                    $reader = New-Object System.IO.StreamReader($request.InputStream, [System.Text.Encoding]::UTF8)
                    $postRaw = $reader.ReadToEnd()
                    $postObj = $postRaw | ConvertFrom-Json
                    if ($postObj.entryId) { $entryId = $postObj.entryId }
                    if ($postObj.to) { $toEmail = $postObj.to }
                    if ($postObj.subject) { $subj = $postObj.subject }
                    if ($postObj.body) { $replyBody = $postObj.body }
                } catch {}
            }

            $respObj = @{ success = $false; message = "No se recibieron parámetros suficientes." }
            try {
                $outlook = New-Object -ComObject Outlook.Application
                $ns = $outlook.GetNameSpace("MAPI")
                
                if ($entryId) {
                    $item = $ns.GetItemFromID($entryId)
                    if ($item) {
                        $reply = $item.Reply()
                        $reply.Body = "$replyBody`n`n--- Mensaje Original ---`n" + $item.Body
                        $reply.Send()
                        $respObj = @{ success = $true; message = "Respuesta enviada vía Outlook con éxito." }
                        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Respuesta enviada a correo original." -ForegroundColor Green
                    }
                } elseif ($toEmail) {
                    $mail = $outlook.CreateItem(0)
                    $mail.To = $toEmail
                    $mail.Subject = if ($subj) { $subj } else { "Respuesta: Solicitud Moonshine Flow" }
                    $mail.Body = $replyBody
                    $mail.Send()
                    $respObj = @{ success = $true; message = "Correo enviado vía Outlook a $toEmail." }
                    Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Correo nuevo enviado a $toEmail." -ForegroundColor Green
                }
            } catch {
                $respObj = @{ success = $false; message = $_.Exception.Message }
            }

            $jsonString = $respObj | ConvertTo-Json
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($jsonString)
            $response.ContentType = "application/json; charset=utf-8"
            $response.ContentLength64 = $bytes.Length
            $response.OutputStream.Write($bytes, 0, $bytes.Length)
            $response.Close()
            continue
        }

        # API: Abrir Outlook
        if ($localPath -eq "/api/open-outlook") {
            try { Start-Process "outlook.exe" -ErrorAction SilentlyContinue } catch {}
            $respObj = @{ success = $true; message = "Outlook iniciado." }
            $jsonString = $respObj | ConvertTo-Json
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($jsonString)
            $response.ContentType = "application/json; charset=utf-8"
            $response.ContentLength64 = $bytes.Length
            $response.OutputStream.Write($bytes, 0, $bytes.Length)
            $response.Close()
            continue
        }

        # API: Health Check / Info
        if ($localPath -eq "/api/network-info") {
            $info = @{
                status = "online"
                port = $port
                outlookRunning = ((Get-Process OUTLOOK -ErrorAction SilentlyContinue) -ne $null)
                time = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
            }
            $jsonString = $info | ConvertTo-Json
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($jsonString)
            $response.ContentType = "application/json; charset=utf-8"
            $response.ContentLength64 = $bytes.Length
            $response.OutputStream.Write($bytes, 0, $bytes.Length)
            $response.Close()
            continue
        }

        # Página de bienvenida si alguien abre http://localhost:8080/ directamente
        $htmlWelcome = @"
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8">
  <title>Sincronizador Moonshine — Activo</title>
  <style>
    body { font-family: system-ui, sans-serif; background: #0f172a; color: #f8fafc; display: flex; align-items: center; justify-content: center; height: 100vh; margin: 0; }
    .card { background: #1e293b; padding: 2.5rem; border-radius: 1.5rem; border: 1px solid #334155; text-align: center; max-width: 480px; box-shadow: 0 25px 50px -12px rgba(0,0,0,0.5); }
    h1 { color: #38bdf8; font-size: 1.5rem; margin-top: 0; }
    .badge { display: inline-block; background: #065f46; color: #34d399; font-weight: bold; font-size: 0.75rem; padding: 0.25rem 0.75rem; border-radius: 9999px; margin-bottom: 1rem; }
    p { font-size: 0.875rem; color: #94a3b8; line-height: 1.5; }
    a { display: inline-block; background: #2563eb; color: #fff; font-weight: bold; text-decoration: none; padding: 0.75rem 1.5rem; border-radius: 0.75rem; margin-top: 1rem; transition: background 0.2s; }
    a:hover { background: #1d4ed8; }
  </style>
</head>
<body>
  <div class="card">
    <div class="badge">Sincronizador Conectado</div>
    <h1>Moonshine Flow Manager</h1>
    <p>El servicio local de sincronización con Microsoft Outlook está funcionando correctamente en el puerto <strong>$port</strong>.</p>
    <p>Ya puedes volver a la aplicación web para escanear tus correos en vivo.</p>
    <a href="https://gemaromoflex.github.io/moonshineplanner/">Ir a Moonshine Flow Manager</a>
  </div>
</body>
</html>
"@
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($htmlWelcome)
        $response.ContentType = "text/html; charset=utf-8"
        $response.ContentLength64 = $bytes.Length
        $response.OutputStream.Write($bytes, 0, $bytes.Length)
        $response.Close()
    }
} finally {
    if ($listener) {
        $listener.Stop()
    }
    Write-Host "`nServidor detenido." -ForegroundColor Yellow
}
