<#
    Get-TSplusMem.ps1
    -----------------------------------------------------------------
    Coleta os valores de memoria da pagina de diagnostico HTML5 do TSplus
    e devolve UM unico valor numerico para o Zabbix Agent (UserParameter).

    Metricas suportadas (parametro -Metric):
        free        -> PresumableFreeMemory (MB)
        total       -> TotalMemory (MB)
        allocated   -> AllocatedMemory (MB)
        percentfree -> (free / total) * 100  (%)  [padrao]
        raw         -> conteudo bruto (debug)

    Uso manual:
        powershell -NoProfile -ExecutionPolicy Bypass -File Get-TSplusMem.ps1 -Metric free
        powershell -NoProfile -ExecutionPolicy Bypass -File Get-TSplusMem.ps1 -Metric percentfree -Url "http://localhost/w0j41"

    Em caso de erro (URL fora do ar, parse falho) retorna -1  -> ideal para
    disparar um trigger de "nodata"/erro no Zabbix.

    OBS locale pt-BR: a metrica percentfree usa PONTO como separador decimal
    (InvariantCulture), pois o Zabbix nao aceita virgula em itens Float.
    -----------------------------------------------------------------
#>

param(
    [string]$Metric = "percentfree",
    [string]$Url    = "http://localhost/w0j41"
)

# Forca TLS moderno e evita travar em proxy do IE
[Net.ServicePointManager]::SecurityProtocol = `
    [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls11

try {
    $resp    = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 10
    $content = $resp.Content
} catch {
    Write-Output -1
    exit 1
}

function Get-MemValue {
    param([string]$Name, [string]$Text)
    # Ex.: "PresumableFreeMemory: 15332mb"
    if ($Text -match "$Name`:\s*(\d+)\s*mb") {
        return [double]$Matches[1]
    }
    return $null
}

$alloc = Get-MemValue -Name "AllocatedMemory"      -Text $content
$free  = Get-MemValue -Name "PresumableFreeMemory" -Text $content
$total = Get-MemValue -Name "TotalMemory"          -Text $content

switch ($Metric.ToLower()) {
    "allocated" {
        if ($alloc -ne $null) { Write-Output ([int]$alloc) } else { Write-Output -1 }
    }
    "free" {
        if ($free -ne $null)  { Write-Output ([int]$free) }  else { Write-Output -1 }
    }
    "total" {
        if ($total -ne $null) { Write-Output ([int]$total) } else { Write-Output -1 }
    }
    "percentfree" {
        if ($total -ne $null -and $total -gt 0 -and $free -ne $null) {
            $pct = [math]::Round(($free / $total) * 100, 2)
            # Forca PONTO como separador decimal (Zabbix nao aceita virgula em Float).
            # Necessario em servidores com locale pt-BR, que por padrao usa virgula.
            Write-Output ($pct.ToString([System.Globalization.CultureInfo]::InvariantCulture))
        } else {
            Write-Output -1
        }
    }
    "raw"   { Write-Output $content }
    default { Write-Output -1 }
}
